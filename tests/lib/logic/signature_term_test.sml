(* libraries: test/unit unicode digest logic *)
(* Milestone M1 unit test suite: Signature and Term (docs/plans/lib/logic.md, M1). *)
structure LogicSignatureTermTests =
struct
  val check = Expect.that

  fun raisesLogicError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle Signature.LogicError _ => true

  fun isLowerHex64 (s : string) : bool =
    let
      fun isHex c =
        (c >= #"0" andalso c <= #"9") orelse (c >= #"a" andalso c <= #"f")
      fun allHex i =
        if i >= String.size s then true
        else isHex (String.sub (s, i)) andalso allHex (i + 1)
    in
      String.size s = 64 andalso allHex 0
    end

  fun eqVar (a : Term.var, b : Term.var) : bool =
    Term.compareVar (a, b) = EQUAL

  fun eqVarList ([], []) = true
    | eqVarList (x :: xs, y :: ys) = eqVar (x, y) andalso eqVarList (xs, ys)
    | eqVarList _ = false

  fun eqPosList ([], []) = true
    | eqPosList (p :: ps, q :: qs) = (p = q) andalso eqPosList (ps, qs)
    | eqPosList _ = false

  fun eqSubstList ([], []) = true
    | eqSubstList ((v1, t1) :: xs, (v2, t2) :: ys) =
        eqVar (v1, v2) andalso Term.equal (t1, t2) andalso eqSubstList (xs, ys)
    | eqSubstList _ = false

  fun isSortedBy (cmp : 'a * 'a -> order) (xs : 'a list) : bool =
    case xs of
      [] => true
    | [_] => true
    | x :: (rest as y :: _) =>
        (case cmp (x, y) of
           LESS => isSortedBy cmp rest
         | _ => false)

  fun memVar (v : Term.var, vs : Term.var list) : bool =
    List.exists (fn u => eqVar (v, u)) vs

  (* ---- 1. Signature: Sorts, Lookup, Order & Caps ---- *)

  fun testSignatureSorts () =
    let
      val s0 = Signature.empty
      val () = check ("maxSorts = 4096", Signature.maxSorts = 4096)
      val () = check ("maxSymbols = 16384", Signature.maxSymbols = 16384)
      val () = check ("empty sorts", List.null (Signature.sorts s0))
      val () = check ("empty symbols", List.null (Signature.symbols s0))
      val () = check ("findSort empty", not (Option.isSome (Signature.findSort (s0, "i"))))
      val () = check ("requireSort empty raises", raisesLogicError (fn () => Signature.requireSort (s0, "i")))

      val (s1, iSort) = Signature.addSort (s0, "i")
      val (s2, bSort) = Signature.addSort (s1, "bool")
      val (s3, nSort) = Signature.addSort (s2, "nat")

      val () = check ("sortName i", Signature.sortName (s3, iSort) = "i")
      val () = check ("sortName bool", Signature.sortName (s3, bSort) = "bool")
      val () = check ("sortName nat", Signature.sortName (s3, nSort) = "nat")
      val () = check ("findSort found", Signature.findSort (s3, "bool") = SOME bSort)
      val () = check ("findSort missing", not (Option.isSome (Signature.findSort (s3, "real"))))
      val () = check ("requireSort found", Signature.requireSort (s3, "nat") = nSort)
      val () = check ("sorts declaration order", Signature.sorts s3 = [iSort, bSort, nSort])

      (* Persistence: s0 and s1 are unaffected by later additions *)
      val () = check ("s0 still empty", List.null (Signature.sorts s0))
      val () = check ("s1 has only i", Signature.sorts s1 = [iSort])
      val () = check ("foreign sort_id rejected in s1",
                      raisesLogicError (fn () => Signature.sortName (s1, bSort)))
      val () = check ("foreign sort_id rejected in empty",
                      raisesLogicError (fn () => Signature.sortName (s0, iSort)))

      (* compareSort total order *)
      val () = check ("compareSort refl", Signature.compareSort (iSort, iSort) = EQUAL)
      val () = check ("compareSort lt", Signature.compareSort (iSort, bSort) = LESS)
      val () = check ("compareSort gt", Signature.compareSort (nSort, bSort) = GREATER)
      val () = check ("sorts strictly sorted", isSortedBy Signature.compareSort (Signature.sorts s3))

      (* Invalid sort additions *)
      val () = check ("empty sort name raises", raisesLogicError (fn () => Signature.addSort (s3, "")))
      val () = check ("duplicate sort name raises", raisesLogicError (fn () => Signature.addSort (s3, "bool")))

      (* Exact maxSorts cap: 4096 ok, 4097th raises *)
      fun addNSorts (0, sigAcc) = sigAcc
        | addNSorts (k, sigAcc) =
            let
              val (sigNext, _) = Signature.addSort (sigAcc, "S" ^ Int.toString k)
            in
              addNSorts (k - 1, sigNext)
            end
      val fullSorts = addNSorts (Signature.maxSorts, Signature.empty)
      val () = check ("full maxSorts count", List.length (Signature.sorts fullSorts) = Signature.maxSorts)
      val () = check ("maxSorts + 1 raises",
                      raisesLogicError (fn () => Signature.addSort (fullSorts, "overflow")))
    in
      ()
    end

  (* ---- 2. Signature: Symbols, Theory Properties & Validation ---- *)

  fun testSignatureSymbolsAndProps () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, bSort) = Signature.addSort (s, "bool")

      val (s, zero) = Signature.addSymbol (s, {
        name = "0", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, one) = Signature.addSymbol (s, {
        name = "1", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, bTrue) = Signature.addSymbol (s, {
        name = "true", argSorts = [], resultSort = bSort, props = [], syntax = NONE
      })
      val (s, neg) = Signature.addSymbol (s, {
        name = "neg", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, add) = Signature.addSymbol (s, {
        name = "add",
        argSorts = [iSort, iSort],
        resultSort = iSort,
        props = [Signature.Associative, Signature.Commutative, Signature.Identity zero],
        syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocLeft))
      })
      val (s, join) = Signature.addSymbol (s, {
        name = "join",
        argSorts = [iSort, iSort],
        resultSort = iSort,
        props = [Signature.Commutative, Signature.Associative, Signature.Idempotent,
                 Signature.Commutative, Signature.Identity zero, Signature.Identity zero],
        syntax = NONE
      })
      val (s, eqPred) = Signature.addSymbol (s, {
        name = "eq",
        argSorts = [iSort, iSort],
        resultSort = bSort,
        props = [],
        syntax = SOME (Signature.infixSpec ("=", 30, Signature.AssocNone))
      })
      val (s, ite) = Signature.addSymbol (s, {
        name = "ite",
        argSorts = [bSort, iSort, iSort],
        resultSort = iSort,
        props = [],
        syntax = SOME {
          parts = [Signature.Token "if", Signature.Hole, Signature.Token "then",
                   Signature.Hole, Signature.Token "else", Signature.Hole],
          precedence = 10,
          assoc = Signature.AssocRight,
          unicodeTokens = NONE
        }
      })

      val () = check ("symbols order",
                      Signature.symbols s = [zero, one, bTrue, neg, add, join, eqPred, ite])
      val () = check ("findSymbol add", Signature.findSymbol (s, "add") = SOME add)
      val () = check ("findSymbol missing", not (Option.isSome (Signature.findSymbol (s, "mul"))))
      val () = check ("requireSymbol eq", Signature.requireSymbol (s, "eq") = eqPred)
      val () = check ("requireSymbol missing raises",
                      raisesLogicError (fn () => Signature.requireSymbol (s, "mul")))

      val () = check ("arity 0", Signature.arity (s, zero) = 0)
      val () = check ("arity 1", Signature.arity (s, neg) = 1)
      val () = check ("arity 2", Signature.arity (s, add) = 2)
      val () = check ("arity 3", Signature.arity (s, ite) = 3)

      val addInfo = Signature.symbolInfo (s, add)
      val () = check ("symbolInfo id", #id addInfo = add)
      val () = check ("symbolInfo name", #name addInfo = "add")
      val () = check ("symbolInfo argSorts", #argSorts addInfo = [iSort, iSort])
      val () = check ("symbolInfo resultSort", #resultSort addInfo = iSort)

      val () = check ("add isCommutative", Signature.isCommutative (s, add))
      val () = check ("add isAssociative", Signature.isAssociative (s, add))
      val () = check ("add isAc", Signature.isAc (s, add))
      val () = check ("add identityOf = SOME zero", Signature.identityOf (s, add) = SOME zero)
      val () = check ("add not isIdempotent", not (Signature.isIdempotent (s, add)))

      val () = check ("join isAc", Signature.isAc (s, join))
      val () = check ("join isIdempotent", Signature.isIdempotent (s, join))
      val () = check ("join identityOf = SOME zero", Signature.identityOf (s, join) = SOME zero)
      val () = check ("join deduplicated props length = 4",
                      List.length (#props (Signature.symbolInfo (s, join))) = 4)

      val () = check ("neg not comm", not (Signature.isCommutative (s, neg)))
      val () = check ("neg not assoc", not (Signature.isAssociative (s, neg)))
      val () = check ("neg not ac", not (Signature.isAc (s, neg)))
      val () = check ("neg no identity", not (Option.isSome (Signature.identityOf (s, neg))))
      val () = check ("neg not idemp", not (Signature.isIdempotent (s, neg)))

      val () = check ("compareSymbol lt", Signature.compareSymbol (zero, add) = LESS)
      val () = check ("compareSymbol eq", Signature.compareSymbol (add, add) = EQUAL)
      val () = check ("compareSymbol gt", Signature.compareSymbol (ite, eqPred) = GREATER)

      (* Foreign sort/symbol for negative checks *)
      val (otherSig0, _) = Signature.addSort (Signature.empty, "a")
      val (otherSig1, _) = Signature.addSort (otherSig0, "b")
      val (otherSig2, foreignSort) = Signature.addSort (otherSig1, "c")
      val (_, foreignSym) = Signature.addSymbol (otherSig2, {
        name = "k", argSorts = [], resultSort = foreignSort, props = [], syntax = NONE
      })

      (* Basic invalid addSymbol cases *)
      val () = check ("empty symbol name raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "", argSorts = [], resultSort = iSort, props = [], syntax = NONE
                        })))
      val () = check ("duplicate symbol name raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "add", argSorts = [], resultSort = iSort, props = [], syntax = NONE
                        })))
      val () = check ("unknown result sort raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_res", argSorts = [], resultSort = foreignSort, props = [], syntax = NONE
                        })))
      val () = check ("unknown arg sort raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_arg", argSorts = [iSort, foreignSort], resultSort = iSort, props = [], syntax = NONE
                        })))

      (* Invalid theory properties *)
      val () = check ("Commutative on nullary raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_c0", argSorts = [], resultSort = iSort,
                          props = [Signature.Commutative], syntax = NONE
                        })))
      val () = check ("Associative on unary raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_a1", argSorts = [iSort], resultSort = iSort,
                          props = [Signature.Associative], syntax = NONE
                        })))
      val () = check ("Idempotent on ternary raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_i3", argSorts = [iSort, iSort, iSort], resultSort = iSort,
                          props = [Signature.Idempotent], syntax = NONE
                        })))
      val () = check ("Commutative on heterogeneous arg sorts raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_het1", argSorts = [iSort, bSort], resultSort = iSort,
                          props = [Signature.Commutative], syntax = NONE
                        })))
      val () = check ("Associative on heterogeneous result sort raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_het2", argSorts = [iSort, iSort], resultSort = bSort,
                          props = [Signature.Associative], syntax = NONE
                        })))
      val () = check ("Identity on non-binary raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_id_arity", argSorts = [iSort], resultSort = iSort,
                          props = [Signature.Identity zero], syntax = NONE
                        })))
      val () = check ("Identity with non-nullary symbol raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_id_unary", argSorts = [iSort, iSort], resultSort = iSort,
                          props = [Signature.Identity neg], syntax = NONE
                        })))
      val () = check ("Identity with wrong-sort constant raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_id_sort", argSorts = [iSort, iSort], resultSort = iSort,
                          props = [Signature.Identity bTrue], syntax = NONE
                        })))
      val () = check ("Identity with undeclared symbol raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (Signature.empty, {
                          name = "never", argSorts = [], resultSort = iSort,
                          props = [Signature.Identity foreignSym], syntax = NONE
                        })))
      val (sSmall, sSmallI) = Signature.addSort (Signature.empty, "i")
      val () = check ("Identity referencing undeclared id in smaller sig raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (sSmall, {
                          name = "bad_id_missing", argSorts = [sSmallI, sSmallI], resultSort = sSmallI,
                          props = [Signature.Identity ite], syntax = NONE
                        })))
      val () = check ("conflicting identities raise",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (s, {
                          name = "bad_two_ids", argSorts = [iSort, iSort], resultSort = iSort,
                          props = [Signature.Identity zero, Signature.Identity one], syntax = NONE
                        })))
      val () = check ("symbolInfo on unknown id raises",
                      raisesLogicError (fn () => Signature.symbolInfo (sSmall, ite)))
      val () = check ("arity on unknown id raises",
                      raisesLogicError (fn () => Signature.arity (sSmall, ite)))

      (* Exact maxSymbols cap: 16384 ok, 16385th raises *)
      fun addNSyms (0, sigAcc) = sigAcc
        | addNSyms (k, sigAcc) =
            let
              val (sigNext, _) = Signature.addSymbol (sigAcc, {
                name = "f" ^ Int.toString k,
                argSorts = [],
                resultSort = sSmallI,
                props = [],
                syntax = NONE
              })
            in
              addNSyms (k - 1, sigNext)
            end
      val fullSyms = addNSyms (Signature.maxSymbols, sSmall)
      val () = check ("full maxSymbols count", List.length (Signature.symbols fullSyms) = Signature.maxSymbols)
      val () = check ("maxSymbols + 1 raises",
                      raisesLogicError (fn () =>
                        Signature.addSymbol (fullSyms, {
                          name = "overflow", argSorts = [], resultSort = sSmallI, props = [], syntax = NONE
                        })))
    in
      ()
    end

  (* ---- 3. Signature: Mixfix Helpers, Validation, setSyntax & Fingerprint ---- *)

  fun testSignatureMixfixAndFingerprint () =
    let
      val inf = Signature.infixSpec ("+", 50, Signature.AssocLeft)
      val pre = Signature.prefixSpec ("~", 80)
      val post = Signature.postfixSpec ("'", 90)
      val outf = Signature.outfixSpec ("|", "|")

      val () = check ("infixSpec parts", #parts inf = [Signature.Hole, Signature.Token "+", Signature.Hole])
      val () = check ("infixSpec prec", #precedence inf = 50)
      val () = check ("infixSpec assoc", #assoc inf = Signature.AssocLeft)
      val () = check ("infixSpec unicode NONE", not (Option.isSome (#unicodeTokens inf)))

      val () = check ("prefixSpec parts", #parts pre = [Signature.Token "~", Signature.Hole])
      val () = check ("prefixSpec prec", #precedence pre = 80)
      val () = check ("prefixSpec assoc", #assoc pre = Signature.AssocNone)

      val () = check ("postfixSpec parts", #parts post = [Signature.Hole, Signature.Token "'"])
      val () = check ("postfixSpec prec", #precedence post = 90)
      val () = check ("postfixSpec assoc", #assoc post = Signature.AssocNone)

      val () = check ("outfixSpec parts", #parts outf = [Signature.Token "|", Signature.Hole, Signature.Token "|"])
      val () = check ("outfixSpec prec = 1000", #precedence outf = 1000)
      val () = check ("outfixSpec assoc", #assoc outf = Signature.AssocNone)

      (* Unicode aliases constructed from pure 7-bit ASCII escapes *)
      val uniAnd = Signature.withUnicode (Signature.infixSpec ("/\\", 40, Signature.AssocRight), ["\226\136\167"])
      val () = check ("withUnicode sets SOME", #unicodeTokens uniAnd = SOME ["\226\136\167"])
      val uniOutf = Signature.withUnicode (outf, ["\226\140\136", "\226\140\137"])
      val () = check ("withUnicode 2 tokens", #unicodeTokens uniOutf = SOME ["\226\140\136", "\226\140\137"])

      (* Helper rejections *)
      val () = check ("infixSpec empty raises",
                      raisesLogicError (fn () => Signature.infixSpec ("", 10, Signature.AssocLeft)))
      val () = check ("prefixSpec empty raises",
                      raisesLogicError (fn () => Signature.prefixSpec ("", 10)))
      val () = check ("postfixSpec empty raises",
                      raisesLogicError (fn () => Signature.postfixSpec ("", 10)))
      val () = check ("outfixSpec empty open raises",
                      raisesLogicError (fn () => Signature.outfixSpec ("", ")")))
      val () = check ("outfixSpec empty close raises",
                      raisesLogicError (fn () => Signature.outfixSpec ("(", "")))
      val () = check ("withUnicode wrong count raises",
                      raisesLogicError (fn () => Signature.withUnicode (outf, ["onlyOne"])))
      val () = check ("withUnicode empty token raises",
                      raisesLogicError (fn () => Signature.withUnicode (outf, ["a", ""])))

      (* Syntax validation in addSymbol and setSyntax *)
      val (s0, iSort) = Signature.addSort (Signature.empty, "i")
      val (s1, c0) = Signature.addSymbol (s0, {
        name = "c0", argSorts = [], resultSort = iSort, props = [],
        syntax = SOME {parts = [Signature.Token "0"], precedence = 1000, assoc = Signature.AssocNone, unicodeTokens = NONE}
      })
      val (s2, u1) = Signature.addSymbol (s1, {
        name = "u1", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s3, b2) = Signature.addSymbol (s2, {
        name = "b2", argSorts = [iSort, iSort], resultSort = iSort, props = [],
        syntax = SOME {parts = [Signature.Hole, Signature.Token "[", Signature.Hole, Signature.Token "]"],
                       precedence = 95, assoc = Signature.AssocLeft, unicodeTokens = NONE}
      })

      val () = check ("nullary syntax accepted", Option.isSome (#syntax (Signature.symbolInfo (s3, c0))))
      val () = check ("indexing syntax accepted", Option.isSome (#syntax (Signature.symbolInfo (s3, b2))))

      val () = check ("empty parts raises",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, c0, {parts = [], precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE})))
      val () = check ("single hole without token raises",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, u1, {parts = [Signature.Hole], precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE})))
      val () = check ("adjacent holes raise",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, b2, {parts = [Signature.Token "f", Signature.Hole, Signature.Hole],
                                                      precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE})))
      val () = check ("two bare adjacent holes raise",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, b2, {parts = [Signature.Hole, Signature.Hole],
                                                      precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE})))
      val () = check ("empty token part raises",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, u1, {parts = [Signature.Token "", Signature.Hole],
                                                      precedence = 10, assoc = Signature.AssocNone, unicodeTokens = NONE})))
      val () = check ("hole count mismatch raises",
                      raisesLogicError (fn () => Signature.setSyntax (s3, u1, inf)))
      val () = check ("unicode count mismatch in setSyntax raises",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, u1, {parts = [Signature.Token "~", Signature.Hole],
                                                      precedence = 80, assoc = Signature.AssocNone,
                                                      unicodeTokens = SOME ["a", "b"]})))
      val () = check ("empty unicode token in setSyntax raises",
                      raisesLogicError (fn () =>
                        Signature.setSyntax (s3, u1, {parts = [Signature.Token "~", Signature.Hole],
                                                      precedence = 80, assoc = Signature.AssocNone,
                                                      unicodeTokens = SOME [""]})))
      val () = check ("setSyntax unknown symbol raises",
                      raisesLogicError (fn () => Signature.setSyntax (s1, b2, inf)))

      val s3WithUni = Signature.setSyntax (s3, u1, uniOutf)
      val () = check ("setSyntax updates syntax",
                      #syntax (Signature.symbolInfo (s3WithUni, u1)) = SOME uniOutf)
      val () = check ("setSyntax preserves old signature",
                      not (Option.isSome (#syntax (Signature.symbolInfo (s3, u1)))))

      (* Fingerprint determinism & sensitivity *)
      val fpEmpty = Signature.fingerprint Signature.empty
      val fpS0 = Signature.fingerprint s0
      val fpS3 = Signature.fingerprint s3
      val fpS3Uni = Signature.fingerprint s3WithUni

      val () = check ("fpEmpty is 64-char hex", isLowerHex64 fpEmpty)
      val () = check ("fpS3 is 64-char hex", isLowerHex64 fpS3)
      val () = check ("fp deterministic", Signature.fingerprint s3 = fpS3)
      val () = check ("fp changes when sort added", fpEmpty <> fpS0)
      val () = check ("fp changes when symbols added", fpS0 <> fpS3)
      val () = check ("fp changes when syntax updated", fpS3 <> fpS3Uni)

      (* Independent identical construction yields identical fingerprint *)
      val (sa, saI) = Signature.addSort (Signature.empty, "i")
      val (sa, saZ) = Signature.addSymbol (sa, {
        name = "0", argSorts = [], resultSort = saI, props = [], syntax = NONE
      })
      val (sa, _) = Signature.addSymbol (sa, {
        name = "+", argSorts = [saI, saI], resultSort = saI,
        props = [Signature.Commutative, Signature.Associative, Signature.Identity saZ],
        syntax = SOME inf
      })
      val (sb, sbI) = Signature.addSort (Signature.empty, "i")
      val (sb, sbZ) = Signature.addSymbol (sb, {
        name = "0", argSorts = [], resultSort = sbI, props = [], syntax = NONE
      })
      val (sb, _) = Signature.addSymbol (sb, {
        name = "+", argSorts = [sbI, sbI], resultSort = sbI,
        props = [Signature.Identity sbZ, Signature.Associative, Signature.Commutative],
        syntax = SOME inf
      })
      val () = check ("fp canonical across prop order", Signature.fingerprint sa = Signature.fingerprint sb)

      (* Different assoc, precedence, unicode, or sort/symbol names change fingerprint *)
      val (sc, scI) = Signature.addSort (Signature.empty, "i")
      val (sc, scZ) = Signature.addSymbol (sc, {
        name = "0", argSorts = [], resultSort = scI, props = [], syntax = NONE
      })
      val (sc, _) = Signature.addSymbol (sc, {
        name = "+", argSorts = [scI, scI], resultSort = scI,
        props = [Signature.Commutative, Signature.Associative, Signature.Identity scZ],
        syntax = SOME (Signature.infixSpec ("+", 50, Signature.AssocRight))
      })
      val (sd, sdI) = Signature.addSort (Signature.empty, "i")
      val (sd, sdZ) = Signature.addSymbol (sd, {
        name = "0", argSorts = [], resultSort = sdI, props = [], syntax = NONE
      })
      val (sd, _) = Signature.addSymbol (sd, {
        name = "+", argSorts = [sdI, sdI], resultSort = sdI,
        props = [Signature.Commutative, Signature.Associative, Signature.Identity sdZ],
        syntax = SOME (Signature.infixSpec ("+", 51, Signature.AssocLeft))
      })
      val (se, seI) = Signature.addSort (Signature.empty, "i")
      val (se, seZ) = Signature.addSymbol (se, {
        name = "0", argSorts = [], resultSort = seI, props = [], syntax = NONE
      })
      val (se, _) = Signature.addSymbol (se, {
        name = "+", argSorts = [seI, seI], resultSort = seI,
        props = [Signature.Commutative, Signature.Associative, Signature.Identity seZ],
        syntax = SOME (Signature.withUnicode (inf, ["\226\138\149"]))
      })
      val (sf, _) = Signature.addSort (Signature.empty, "j")
      val () = check ("fp sensitive to assoc", Signature.fingerprint sa <> Signature.fingerprint sc)
      val () = check ("fp sensitive to precedence", Signature.fingerprint sa <> Signature.fingerprint sd)
      val () = check ("fp sensitive to unicodeTokens", Signature.fingerprint sa <> Signature.fingerprint se)
      val () = check ("fp sensitive to sort name", Signature.fingerprint s0 <> Signature.fingerprint sf)

      (* Doc comment examples *)
      val () = check ("SIGNATURE.addSort doc example",
                      let val (s, id) = Signature.addSort (Signature.empty, "i")
                      in Signature.sortName (s, id) = "i" end)
      val () = check ("SIGNATURE.infixSpec doc example",
                      List.length (#parts (Signature.infixSpec ("+", 50, Signature.AssocLeft))) = 3)
    in
      ()
    end

  (* ---- 4. Term: Constructors, Ordering, Equality & Sort Validation ---- *)

  fun testTermBasicsAndSortChecking () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, bSort) = Signature.addSort (s, "bool")
      val (s, zero) = Signature.addSymbol (s, {
        name = "0", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, succ) = Signature.addSymbol (s, {
        name = "s", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, add) = Signature.addSymbol (s, {
        name = "add", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, eqSym) = Signature.addSymbol (s, {
        name = "eq", argSorts = [iSort, iSort], resultSort = bSort, props = [], syntax = NONE
      })
      val (s, ite) = Signature.addSymbol (s, {
        name = "ite", argSorts = [bSort, iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })

      val vx = Term.mkVar ("x", iSort)
      val vx1 : Term.var = {name = "x", index = 1, sort = iSort}
      val vxb : Term.var = {name = "x", index = 0, sort = bSort}
      val vy = Term.mkVar ("y", iSort)
      val vb = Term.mkVar ("p", bSort)

      val () = check ("maxTermDepth = 512", Term.maxTermDepth = 512)
      val () = check ("maxTermNodes = 200000", Term.maxTermNodes = 200000)
      val () = check ("mkVar index 0", #index vx = 0 andalso #name vx = "x" andalso #sort vx = iSort)
      val () = check ("mkConst", Term.equal (Term.mkConst zero, Term.App (zero, [])))

      (* compareVar lexicographic (name, index, sort) *)
      val () = check ("compareVar name", Term.compareVar (vb, vx) = LESS)
      val () = check ("compareVar index", Term.compareVar (vx, vx1) = LESS)
      val () = check ("compareVar sort", Term.compareVar (vx, vxb) = LESS)
      val () = check ("compareVar eq", Term.compareVar (vx, vx) = EQUAL)
      val () = check ("compareVar gt", Term.compareVar (vy, vx1) = GREATER)

      val t0 = Term.mkConst zero
      val t1 = Term.App (succ, [Term.Var vx])
      val t2 = Term.App (add, [t1, Term.Var vy])
      val tEq = Term.App (eqSym, [t2, t0])
      val tIte = Term.App (ite, [tEq, t1, t2])

      (* compare & equal consistency *)
      val () = check ("Var < App", Term.compare (Term.Var vy, t0) = LESS)
      val () = check ("App > Var", Term.compare (t0, Term.Var vx) = GREATER)
      val () = check ("App symbol order", Term.compare (t0, t1) = LESS)
      val () = check ("App arg lex order",
                      Term.compare (Term.App (add, [t0, Term.Var vx]),
                                    Term.App (add, [t0, Term.Var vy])) = LESS)
      val () = check ("compare refl = EQUAL", Term.compare (tIte, tIte) = EQUAL)
      val () = check ("equal true", Term.equal (tIte, tIte))
      val () = check ("equal false", not (Term.equal (t1, t2)))

      (* Well-sorted checks *)
      val () = check ("sortOf var", Term.sortOf (s, Term.Var vx) = iSort)
      val () = check ("sortOf const", Term.sortOf (s, t0) = iSort)
      val () = check ("sortOf eq", Term.sortOf (s, tEq) = bSort)
      val () = check ("sortOf ite", Term.sortOf (s, tIte) = iSort)
      val () = (Term.validate (s, tIte); check ("validate ok", true))

      (* Ill-sorted & invalid rejections *)
      val () = check ("ill-sorted arg raises",
                      raisesLogicError (fn () => Term.sortOf (s, Term.App (succ, [Term.Var vb]))))
      val () = check ("ill-sorted nested arg raises",
                      raisesLogicError (fn () => Term.validate (s, Term.App (ite, [t1, t1, t2]))))
      val () = check ("arity too few raises",
                      raisesLogicError (fn () => Term.sortOf (s, Term.App (add, [t0]))))
      val () = check ("arity too many raises",
                      raisesLogicError (fn () => Term.sortOf (s, Term.App (zero, [t0]))))

      val (smallSig, smallI) = Signature.addSort (Signature.empty, "i")
      val () = check ("unknown var sort raises",
                      raisesLogicError (fn () => Term.sortOf (smallSig, Term.Var vb)))
      val () = check ("unknown symbol raises",
                      raisesLogicError (fn () => Term.sortOf (smallSig, Term.App (ite, [tEq, t1, t2]))))
      val () = check ("valid var in smallSig", Term.sortOf (smallSig, Term.Var (Term.mkVar ("z", smallI))) = smallI)

      (* Metrics, vars, isGround, occurs *)
      val () = check ("size var = 1", Term.size (Term.Var vx) = 1)
      val () = check ("size const = 1", Term.size t0 = 1)
      val () = check ("size t2 = 4", Term.size t2 = 4)
      val () = check ("size tIte = 13", Term.size tIte = 13)
      val () = check ("depth var = 0", Term.depth (Term.Var vx) = 0)
      val () = check ("depth const = 0", Term.depth t0 = 0)
      val () = check ("depth t1 = 1", Term.depth t1 = 1)
      val () = check ("depth t2 = 2", Term.depth t2 = 2)
      val () = check ("depth tEq = 3", Term.depth tEq = 3)
      val () = check ("depth tIte = 4", Term.depth tIte = 4)

      val mixedVarsTerm = Term.App (ite, [Term.Var vxb, Term.App (add, [Term.Var vy, Term.Var vx1]), Term.Var vx])
      val () = check ("vars sorted & deduplicated",
                      eqVarList (Term.vars mixedVarsTerm, [vx, vxb, vx1, vy]))
      val () = check ("vars ground = []", List.null (Term.vars (Term.App (succ, [t0]))))
      val () = check ("isGround true", Term.isGround (Term.App (add, [t0, Term.App (succ, [t0])])))
      val () = check ("isGround false", not (Term.isGround t2))
      val () = check ("occurs true", Term.occurs (vy, tIte))
      val () = check ("occurs false", not (Term.occurs (vb, tIte)))
      val () = check ("occurs distinguishes index", not (Term.occurs (vx1, tIte)))

      (* Doc comment examples *)
      val () = check ("TERM.mkVar doc example",
                      let val (_, i) = Signature.addSort (Signature.empty, "i")
                          val v = Term.mkVar ("x", i)
                      in #index v = 0 end)
      val () = check ("TERM.size doc example",
                      let val (_, i) = Signature.addSort (Signature.empty, "i")
                      in Term.size (Term.Var (Term.mkVar ("x", i))) = 1 end)
    in
      ()
    end

  (* ---- 5. Term: Bomb Resistance (Depth > 512, 30-Step DAG, Exact Bounds) ---- *)

  fun testTermBombResistance () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, f1) = Signature.addSymbol (s, {
        name = "f1", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, f2) = Signature.addSymbol (s, {
        name = "f2", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, c0) = Signature.addSymbol (s, {
        name = "c", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)

      fun nestUnary (0, base) = base
        | nestUnary (n, base) = nestUnary (n - 1, Term.App (f1, [base]))

      val depth512 = nestUnary (Term.maxTermDepth, Term.Var vx)
      val depth513 = nestUnary (Term.maxTermDepth + 1, Term.Var vx)
      val depth600 = nestUnary (600, Term.Var vx)

      val () = check ("depth 512 exact", Term.depth depth512 = 512)
      val () = check ("depth 512 sortOf ok", Term.sortOf (s, depth512) = iSort)
      val () = (Term.validate (s, depth512); check ("depth 512 validate ok", true))
      val () = check ("depth 513 sortOf raises", raisesLogicError (fn () => Term.sortOf (s, depth513)))
      val () = check ("depth 513 validate raises", raisesLogicError (fn () => Term.validate (s, depth513)))
      val () = check ("depth 600 validate raises", raisesLogicError (fn () => Term.validate (s, depth600)))
      val () = check ("depth 513 applySubst empty raises",
                      raisesLogicError (fn () => Term.applySubst (Term.emptySubst, depth513)))

      (* 30-step shared-DAG exponential bomb: 2^31 - 1 logical nodes, depth 30 *)
      fun makeDagBomb (0, base) = base
        | makeDagBomb (k, base) = makeDagBomb (k - 1, Term.App (f2, [base, base]))
      val dagBomb30 = makeDagBomb (30, Term.Var vx)

      val () = check ("30-step DAG bomb sortOf raises fast",
                      raisesLogicError (fn () => Term.sortOf (s, dagBomb30)))
      val () = check ("30-step DAG bomb validate raises fast",
                      raisesLogicError (fn () => Term.validate (s, dagBomb30)))
      val () = check ("30-step DAG bomb applySubst empty raises fast",
                      raisesLogicError (fn () => Term.applySubst (Term.emptySubst, dagBomb30)))
      val () = check ("30-step DAG bomb applySubst non-empty raises fast",
                      raisesLogicError (fn () =>
                        Term.applySubst (Term.singletonSubst (vx, Term.mkConst c0), dagBomb30)))

      (* Substitution-induced depth bomb: 300 + 300 > 512 *)
      val depth300x = nestUnary (300, Term.Var vx)
      val depth300y = nestUnary (300, Term.Var vy)
      val depth212y = nestUnary (212, Term.Var vy)
      val depth213y = nestUnary (213, Term.Var vy)
      val ok512Sub = Term.applySubst (Term.singletonSubst (vx, depth212y), depth300x)
      val () = check ("applySubst depth 300+212 = 512 ok", Term.depth ok512Sub = 512)
      val () = check ("applySubst depth 300+213 = 513 raises",
                      raisesLogicError (fn () =>
                        Term.applySubst (Term.singletonSubst (vx, depth213y), depth300x)))
      val () = check ("applySubst depth 300+300 = 600 raises",
                      raisesLogicError (fn () =>
                        Term.applySubst (Term.singletonSubst (vx, depth300y), depth300x)))

      (* Exact maxTermNodes boundary: 200,000 ok, 200,001 rejected *)
      fun makeExactNodes (n : int) : Term.t =
        if n <= 1 then Term.mkConst c0
        else if n mod 2 = 1 then
          let
            val half = makeExactNodes (n div 2)
          in
            Term.App (f2, [half, half])
          end
        else
          Term.App (f1, [makeExactNodes (n - 1)])

      val nodesExact = makeExactNodes Term.maxTermNodes
      val nodesOver = makeExactNodes (Term.maxTermNodes + 1)
      val () = check ("exact 200000 nodes sortOf ok", Term.sortOf (s, nodesExact) = iSort)
      val () = (Term.validate (s, nodesExact); check ("exact 200000 nodes validate ok", true))
      val () = check ("exact 200000 nodes applySubst empty ok",
                      Term.equal (Term.applySubst (Term.emptySubst, nodesExact), nodesExact))
      val () = check ("200001 nodes sortOf raises",
                      raisesLogicError (fn () => Term.sortOf (s, nodesOver)))
      val () = check ("200001 nodes validate raises",
                      raisesLogicError (fn () => Term.validate (s, nodesOver)))
      val () = check ("200001 nodes applySubst empty raises",
                      raisesLogicError (fn () => Term.applySubst (Term.emptySubst, nodesOver)))

      (* Substitution-induced node explosion via shared RHS *)
      (* 16-step DAG has 2^17 - 1 = 131,071 nodes <= 200,000 *)
      val dag16 = makeDagBomb (16, Term.mkConst c0)
      val () = check ("dag16 validate ok (131071 nodes)",
                      Term.sortOf (s, dag16) = iSort)
      (* App(f2, [x, x]) with x |-> dag16 has 1 + 2*131071 = 262,143 > 200,000 nodes *)
      val () = check ("applySubst node bomb raises",
                      raisesLogicError (fn () =>
                        Term.applySubst (Term.singletonSubst (vx, dag16),
                                         Term.App (f2, [Term.Var vx, Term.Var vx]))))

      (* Exponential substitution composition chain: x_i |-> f2(x_{i+1}, x_{i+1}) *)
      fun varK k : Term.var = {name = "v", index = k, sort = iSort}
      fun composeChain (k, n, subAcc) =
        if k >= n then subAcc
        else
          let
            val step = Term.singletonSubst (varK k, Term.App (f2, [Term.Var (varK (k + 1)), Term.Var (varK (k + 1))]))
          in
            composeChain (k + 1, n, Term.composeSubst (step, subAcc))
          end
      val () = check ("exponential composeSubst bomb raises",
                      raisesLogicError (fn () =>
                        composeChain (1, 25, Term.singletonSubst (varK 0, Term.App (f2, [Term.Var (varK 1), Term.Var (varK 1)])))))
    in
      ()
    end

  (* ---- 6. Term: Positions, subtermAt & replaceAt ---- *)

  fun testTermPositions () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, c) = Signature.addSymbol (s, {
        name = "c", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, f) = Signature.addSymbol (s, {
        name = "f", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, g) = Signature.addSymbol (s, {
        name = "g", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })

      val vx = Term.Var (Term.mkVar ("x", iSort))
      val vy = Term.Var (Term.mkVar ("y", iSort))
      val tc = Term.mkConst c
      (* f(x, g(y, c)) *)
      val tm = Term.App (f, [vx, Term.App (g, [vy, tc])])

      val () = check ("positions var", eqPosList (Term.positions vx, [[]]))
      val () = check ("nonVarPositions var", eqPosList (Term.nonVarPositions vx, []))
      val () = check ("positions const", eqPosList (Term.positions tc, [[]]))
      val () = check ("nonVarPositions const", eqPosList (Term.nonVarPositions tc, [[]]))

      val expectedPos = [[], [0], [1], [1, 0], [1, 1]]
      val expectedNonVar = [[], [1], [1, 1]]
      val () = check ("positions preorder", eqPosList (Term.positions tm, expectedPos))
      val () = check ("nonVarPositions preorder", eqPosList (Term.nonVarPositions tm, expectedNonVar))

      val () = check ("subtermAt root", Term.equal (Term.subtermAt (tm, []), tm))
      val () = check ("subtermAt [0]", Term.equal (Term.subtermAt (tm, [0]), vx))
      val () = check ("subtermAt [1]", Term.equal (Term.subtermAt (tm, [1]), Term.App (g, [vy, tc])))
      val () = check ("subtermAt [1, 0]", Term.equal (Term.subtermAt (tm, [1, 0]), vy))
      val () = check ("subtermAt [1, 1]", Term.equal (Term.subtermAt (tm, [1, 1]), tc))

      (* Round-trip: replaceAt (tm, p, subtermAt (tm, p)) = tm for all valid p *)
      val () = check ("subtermAt/replaceAt identity at all positions",
                      List.all
                        (fn p => Term.equal (Term.replaceAt (tm, p, Term.subtermAt (tm, p)), tm))
                        (Term.positions tm))

      val replaced = Term.replaceAt (tm, [1, 0], tc)
      val () = check ("replaceAt [1, 0]",
                      Term.equal (replaced, Term.App (f, [vx, Term.App (g, [tc, tc])])))
      val () = check ("replaceAt root",
                      Term.equal (Term.replaceAt (tm, [], vx), vx))

      (* Out-of-bounds rejections *)
      val () = check ("subtermAt negative index raises",
                      raisesLogicError (fn () => Term.subtermAt (tm, [~1])))
      val () = check ("subtermAt out of bounds raises",
                      raisesLogicError (fn () => Term.subtermAt (tm, [2])))
      val () = check ("subtermAt below var raises",
                      raisesLogicError (fn () => Term.subtermAt (tm, [0, 0])))
      val () = check ("subtermAt below const raises",
                      raisesLogicError (fn () => Term.subtermAt (tm, [1, 1, 0])))
      val () = check ("replaceAt negative index raises",
                      raisesLogicError (fn () => Term.replaceAt (tm, [~1], tc)))
      val () = check ("replaceAt out of bounds raises",
                      raisesLogicError (fn () => Term.replaceAt (tm, [1, 2], tc)))
      val () = check ("replaceAt below var raises",
                      raisesLogicError (fn () => Term.replaceAt (tm, [0, 0], tc)))
      val () = check ("replaceAt below const raises",
                      raisesLogicError (fn () => Term.replaceAt (tm, [1, 1, 0], tc)))
    in
      ()
    end

  (* ---- 7. Term: Substitutions, Composition, Renaming & Variant ---- *)

  fun testTermSubstitutionsAndVariants () =
    let
      val (s, iSort) = Signature.addSort (Signature.empty, "i")
      val (s, bSort) = Signature.addSort (s, "bool")
      val (s, a) = Signature.addSymbol (s, {
        name = "a", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, b) = Signature.addSymbol (s, {
        name = "b", argSorts = [], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, f) = Signature.addSymbol (s, {
        name = "f", argSorts = [iSort, iSort], resultSort = iSort, props = [], syntax = NONE
      })
      val (s, g) = Signature.addSymbol (s, {
        name = "g", argSorts = [iSort], resultSort = iSort, props = [], syntax = NONE
      })

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val vu = Term.mkVar ("u", iSort)
      val vv = Term.mkVar ("v", iSort)
      val vp = Term.mkVar ("p", bSort)

      val ta = Term.mkConst a
      val tb = Term.mkConst b

      (* Basic subst operations *)
      val () = check ("emptySubst domain", List.null (Term.substDomain Term.emptySubst))
      val () = check ("emptySubst toList", List.null (Term.substToList Term.emptySubst))
      val () = check ("lookup empty", not (Option.isSome (Term.lookupSubst (Term.emptySubst, vx))))

      val sSingle = Term.singletonSubst (vx, ta)
      val () = check ("singleton lookup",
                      case Term.lookupSubst (sSingle, vx) of
                        SOME t => Term.equal (t, ta)
                      | NONE => false)
      val sExt = Term.extendSubst (Term.extendSubst (sSingle, vy, tb), vx, Term.App (g, [ta]))
      val () = check ("extendSubst updates existing",
                      case Term.lookupSubst (sExt, vx) of
                        SOME t => Term.equal (t, Term.App (g, [ta]))
                      | NONE => false)

      (* substFromList: sorting, duplicate identical ok, conflicting raises *)
      val sFrom = Term.substFromList [(vz, ta), (vx, tb), (vy, Term.Var vz), (vx, tb)]
      val () = check ("substDomain sorted", eqVarList (Term.substDomain sFrom, [vx, vy, vz]))
      val () = check ("substToList sorted",
                      eqSubstList (Term.substToList sFrom, [(vx, tb), (vy, Term.Var vz), (vz, ta)]))
      val () = check ("substFromList conflicting raises",
                      raisesLogicError (fn () => Term.substFromList [(vx, ta), (vx, tb)]))

      (* Simultaneous applySubst: [x |-> y, y |-> a] on f(x, y) => f(y, a), NOT f(a, a) *)
      val sSim = Term.substFromList [(vx, Term.Var vy), (vy, ta)]
      val tXY = Term.App (f, [Term.Var vx, Term.Var vy])
      val () = check ("applySubst is simultaneous",
                      Term.equal (Term.applySubst (sSim, tXY), Term.App (f, [Term.Var vy, ta])))

      (* restrictSubst *)
      val sRestr = Term.restrictSubst (sFrom, [vz, vx, vu, vx])
      val () = check ("restrictSubst keeps only specified vars",
                      eqSubstList (Term.substToList sRestr, [(vx, tb), (vz, ta)]))

      (* composeSubst laws *)
      val s1 = Term.substFromList [(vx, Term.App (g, [Term.Var vy])), (vy, Term.Var vz)]
      val s2 = Term.substFromList [(vy, ta), (vz, Term.App (f, [Term.Var vx, tb])), (vu, ta)]
      val s3 = Term.substFromList [(vx, tb), (vu, Term.Var vv)]
      val s21 = Term.composeSubst (s2, s1)

      val sampleTerms = [
        Term.Var vx, Term.Var vy, Term.Var vz, Term.Var vu, Term.Var vv, ta,
        Term.App (f, [Term.Var vx, Term.App (g, [Term.Var vy])]),
        Term.App (f, [Term.App (f, [Term.Var vz, Term.Var vu]), Term.Var vx])
      ]
      val () = check ("composeSubst semantics: apply(s2 o s1, t) = apply(s2, apply(s1, t))",
                      List.all
                        (fn t =>
                           Term.equal (Term.applySubst (s21, t),
                                       Term.applySubst (s2, Term.applySubst (s1, t))))
                        sampleTerms)

      val lhsAssoc = Term.composeSubst (s3, Term.composeSubst (s2, s1))
      val rhsAssoc = Term.composeSubst (Term.composeSubst (s3, s2), s1)
      val () = check ("composeSubst associativity (extensional)",
                      List.all
                        (fn t =>
                           Term.equal (Term.applySubst (lhsAssoc, t),
                                       Term.applySubst (rhsAssoc, t)))
                        sampleTerms)
      val () = check ("composeSubst associativity (canonical binding lists)",
                      eqSubstList (Term.substToList lhsAssoc, Term.substToList rhsAssoc))

      (* Trivial identity bindings dropped by composeSubst *)
      val swap = Term.substFromList [(vx, Term.Var vy), (vy, Term.Var vx)]
      val swapSq = Term.composeSubst (swap, swap)
      val () = check ("composeSubst drops trivial v |-> Var v", List.null (Term.substToList swapSq))

      (* renameApart *)
      val (groundRen, groundSub) = Term.renameApart ([vx, vy], Term.App (f, [ta, tb]))
      val () = check ("renameApart ground unchanged", Term.equal (groundRen, Term.App (f, [ta, tb])))
      val () = check ("renameApart ground empty subst", List.null (Term.substToList groundSub))

      val vx5 : Term.var = {name = "x", index = 5, sort = iSort}
      val avoid = [vx5, {name = "y", index = 12, sort = iSort}, {name = "z", index = 3, sort = iSort}]
      val tmWithSameNameDiffIdx =
        Term.App (f, [Term.Var vx, Term.App (f, [Term.Var vx5, Term.Var vy])])
      val (renTm, renSub) = Term.renameApart (avoid, tmWithSameNameDiffIdx)
      val renVars = Term.vars renTm
      val () = check ("renameApart result matches applySubst",
                      Term.equal (renTm, Term.applySubst (renSub, tmWithSameNameDiffIdx)))
      val () = check ("renameApart subst isRenaming", Term.isRenaming renSub)
      val () = check ("renameApart result is variant of original",
                      Term.variant (tmWithSameNameDiffIdx, renTm))
      val () = check ("renameApart preserves variable count (no collision)",
                      List.length renVars = List.length (Term.vars tmWithSameNameDiffIdx))
      val () = check ("renameApart disjoint from avoidVars",
                      List.all (fn v => not (memVar (v, avoid))) renVars)
      val () = check ("renameApart disjoint from original vars",
                      List.all (fn v => not (memVar (v, Term.vars tmWithSameNameDiffIdx))) renVars)
      val () = check ("renameApart indices strictly > max(avoid @ vars)",
                      List.all (fn v => #index v > 12) renVars)
      val () = check ("renameApart preserves sort",
                      Term.sortOf (s, renTm) = iSort)

      (* renameApart distinguishes variables sharing name+index with different sorts *)
      val (sMix, pairSym) = Signature.addSymbol (s, {
        name = "pair", argSorts = [iSort, bSort], resultSort = iSort, props = [], syntax = NONE
      })
      val vxBool : Term.var = {name = "x", index = 0, sort = bSort}
      val mixedSortTm = Term.App (pairSym, [Term.Var vx, Term.Var vxBool])
      val (renMix, renMixSub) = Term.renameApart ([vx, vxBool], mixedSortTm)
      val () = check ("renameApart preserves mixed sorts", Term.sortOf (sMix, renMix) = iSort)
      val () = check ("renameApart mixed sorts isRenaming", Term.isRenaming renMixSub)
      val () = check ("renameApart mixed sorts variant", Term.variant (mixedSortTm, renMix))
      val () = check ("renameApart mixed sorts 2 distinct vars", List.length (Term.vars renMix) = 2)

      (* isRenaming *)
      val () = check ("isRenaming empty", Term.isRenaming Term.emptySubst)
      val () = check ("isRenaming single same sort", Term.isRenaming (Term.singletonSubst (vx, Term.Var vy)))
      val () = check ("isRenaming swap", Term.isRenaming swap)
      val () = check ("isRenaming shift",
                      Term.isRenaming (Term.substFromList [(vx, Term.Var vy), (vy, Term.Var vz)]))
      val () = check ("isRenaming rejects non-var RHS",
                      not (Term.isRenaming (Term.singletonSubst (vx, ta))))
      val () = check ("isRenaming rejects sort mismatch",
                      not (Term.isRenaming (Term.singletonSubst (vx, Term.Var vp))))
      val () = check ("isRenaming rejects non-injective collapse",
                      not (Term.isRenaming (Term.substFromList [(vx, Term.Var vz), (vy, Term.Var vz)])))
      val () = check ("isRenaming rejects identity+collapse",
                      not (Term.isRenaming (Term.substFromList [(vx, Term.Var vx), (vy, Term.Var vx)])))

      (* variant *)
      val tA = Term.App (f, [Term.Var vx, Term.App (g, [Term.Var vy])])
      val tB = Term.App (f, [Term.Var vy, Term.App (g, [Term.Var vx])])
      val tC = Term.App (f, [Term.Var vy, Term.App (g, [Term.Var vz])])
      val tCollapse = Term.App (f, [Term.Var vz, Term.App (g, [Term.Var vz])])
      val tRepeat1 = Term.App (f, [Term.Var vx, Term.App (g, [Term.Var vx])])
      val tRepeat2 = Term.App (f, [Term.Var vu, Term.App (g, [Term.Var vu])])

      val () = check ("variant reflexive", Term.variant (tA, tA))
      val () = check ("variant swap", Term.variant (tA, tB) andalso Term.variant (tB, tA))
      val () = check ("variant shift", Term.variant (tA, tC) andalso Term.variant (tC, tA))
      val () = check ("variant repeated var", Term.variant (tRepeat1, tRepeat2))
      val () = check ("variant rejects collapse", not (Term.variant (tA, tCollapse)))
      val () = check ("variant rejects split", not (Term.variant (tCollapse, tA)))
      val () = check ("variant rejects sort mismatch", not (Term.variant (Term.Var vx, Term.Var vp)))
      val () = check ("variant rejects var vs const", not (Term.variant (Term.Var vx, ta)))
      val () = check ("variant rejects distinct consts", not (Term.variant (ta, tb)))
      val () = check ("variant ground equal", Term.variant (Term.App (f, [ta, tb]), Term.App (f, [ta, tb])))
      val () = check ("variant rejects distinct symbols",
                      not (Term.variant (Term.App (g, [Term.Var vx]), Term.App (f, [Term.Var vx, Term.Var vy]))))
    in
      ()
    end

  val tests =
    Test.describe "logic/signature_term"
      [Test.it "signature-sorts-and-caps" testSignatureSorts,
       Test.it "signature-symbols-props-and-validation" testSignatureSymbolsAndProps,
       Test.it "signature-mixfix-and-fingerprint" testSignatureMixfixAndFingerprint,
       Test.it "term-basics-ordering-and-sort-checking" testTermBasicsAndSortChecking,
       Test.it "term-bomb-resistance" testTermBombResistance,
       Test.it "term-positions-subterm-and-replace" testTermPositions,
       Test.it "term-substitutions-renaming-and-variant" testTermSubstitutionsAndVariants]
end

structure LogicSignatureTermTestsMain =
  Main (struct val name = "logic/signature_term" val tests = LogicSignatureTermTests.tests end)
val () = LogicSignatureTermTestsMain.main ()
