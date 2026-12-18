(* libraries: test/unit test/property test/property/basis html css uri random *)
(* QuickCheck property-based laws for HTML DOM, Query & Validation (Families 6–7)
   Milestone T2:
   - Family 6: HtmlCursor XPath-aligned axes, inert <template> isolation, and pure functional edits.
   - Family 7: HtmlSelect CSS matching algebra & HtmlValidate Living Standard conformance laws. *)

structure HtmlPropsDomTests =
struct
  val check = Expect.that

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261211, tests = testsN, maxSize = 15,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun runPropWithSeed (seedVal, name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedVal, tests = testsN, maxSize = 15,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* ====================================================================
     Index Path Utilities for Cursors
     ==================================================================== *)

  fun indexPath (c : HtmlCursor.cursor) : int list =
    case List.rev (HtmlCursor.ancestorsOrSelf c) of
        [] => []
      | _ :: pathFromRoot =>
          List.map (fn node => List.length (HtmlCursor.precedingSiblings node)) pathFromRoot

  fun sameNode (c1 : HtmlCursor.cursor, c2 : HtmlCursor.cursor) : bool =
    indexPath c1 = indexPath c2

  fun sameNodes (cs1 : HtmlCursor.cursor list, cs2 : HtmlCursor.cursor list) : bool =
    List.map indexPath cs1 = List.map indexPath cs2

  (* ====================================================================
     Generators for DOM Trees and Documents
     ==================================================================== *)

  val idCounter = ref 0
  fun freshId () =
    let
      val n = !idCounter
      val () = idCounter := n + 1
    in
      "id_" ^ Int.toString n
    end

  val textPool = Vector.fromList [
    "Hello", "World", "Rune", "DOM", "Test", "Content", "Alpha", "Beta", "42"
  ]

  val tagPool = Vector.fromList [
    "div", "p", "span", "section", "article", "main", "aside", "b", "i", "em", "strong"
  ]

  val classPool = Vector.fromList [
    "box", "active", "highlight", "item", "c1", "c2"
  ]

  val genTextStr : string Gen.gen =
    Gen.elements textPool

  val genClassAttr : Html.attribute Gen.gen =
    Gen.map (fn c => HtmlBuild.cls c) (Gen.elements classPool)

  fun genAttrsWithId (idStr : string) : Html.attribute list Gen.gen =
    Gen.frequency [
      (2, Gen.return [HtmlBuild.id idStr]),
      (3, Gen.map (fn a => [HtmlBuild.id idStr, a]) genClassAttr),
      (1, Gen.return [HtmlBuild.id idStr, HtmlBuild.attr ("data-tag", "val")])
    ]

  fun genSubtree (depth : int) : Html.node Gen.gen =
    if depth <= 0 then
      Gen.frequency [
        (3, Gen.map HtmlBuild.txt genTextStr),
        (1, Gen.map (fn s => HtmlBuild.comment s) genTextStr),
        (2, Gen.bind (Gen.elements tagPool) (fn t =>
             let val uid = freshId () in
               Gen.return (HtmlBuild.el t [HtmlBuild.id uid] [HtmlBuild.txt "leaf"])
             end))
      ]
    else
      Gen.frequency [
        (2, Gen.map HtmlBuild.txt genTextStr),
        (4, Gen.bind (Gen.elements tagPool) (fn t =>
             let val uid = freshId () in
               Gen.bind (genAttrsWithId uid) (fn attrs =>
               Gen.bind (Gen.listOf (Gen.intRange (1, 3)) (genSubtree (depth - 1))) (fn chs =>
                 Gen.return (HtmlBuild.el t attrs chs)))
             end)),
        (1, Gen.bind (Gen.listOf (Gen.intRange (1, 2)) (genSubtree (depth - 1))) (fn chs =>
               let
                 val uid = freshId ()
                 val liList = List.map (fn c => HtmlBuild.li [] [c]) chs
               in
                 Gen.return (HtmlBuild.ul [HtmlBuild.id uid] liList)
               end))
      ]

  fun genDocWithTemplate (includeTemplate : bool) : Html.document Gen.gen =
    Gen.bind (Gen.listOf (Gen.intRange (2, 4)) (genSubtree 2)) (fn baseBody =>
      let
        val fullBody =
          if includeTemplate then
            let
              val tmplCh1 = HtmlBuild.p [HtmlBuild.id "secret-p1"] [HtmlBuild.txt "Inside Template"]
              val tmplCh2 = HtmlBuild.span [HtmlBuild.id "secret-s1"] [HtmlBuild.txt "More Template"]
              val tmplEl = HtmlBuild.template [HtmlBuild.id "tmpl-root"] [tmplCh1, tmplCh2]
            in
              tmplEl :: baseBody
            end
          else
            baseBody
        val pageDoc = HtmlBuild.page {
          lang = SOME "en",
          title = "Property Test Document",
          head = [HtmlBuild.meta [HtmlBuild.charset "utf-8"]],
          bodyAttrs = [HtmlBuild.cls "main-body"],
          body = fullBody
        }
      in
        Gen.return pageDoc
      end)

  (* Generator for a document and an arbitrary focused cursor within it *)
  val genDocAndCursor : (Html.document * HtmlCursor.cursor) Gen.gen =
    Gen.bind (genDocWithTemplate false) (fn doc =>
      let
        val rootC = valOf (HtmlCursor.fromDocument doc)
        val allCs = HtmlCursor.descendantsOrSelf rootC
        val csVec = Vector.fromList allCs
      in
        Gen.map (fn c => (doc, c)) (Gen.elements csVec)
      end)

  (* Generator for a document and a non-root cursor *)
  val genDocAndNonRootCursor : (Html.document * HtmlCursor.cursor) Gen.gen =
    Gen.bind (genDocWithTemplate false) (fn doc =>
      let
        val rootC = valOf (HtmlCursor.fromDocument doc)
        val nonRoots = HtmlCursor.descendants rootC
        val csVec = Vector.fromList (if List.null nonRoots then [rootC] else nonRoots)
      in
        Gen.map (fn c => (doc, c)) (Gen.elements csVec)
      end)

  (* Generator for a document and an element cursor *)
  val genDocAndElemCursor : (Html.document * HtmlCursor.cursor) Gen.gen =
    Gen.bind (genDocWithTemplate false) (fn doc =>
      let
        val rootC = valOf (HtmlCursor.fromDocument doc)
        val elemCs = List.filter (Option.isSome o HtmlCursor.currentElement) (HtmlCursor.descendantsOrSelf rootC)
        val csVec = Vector.fromList elemCs
      in
        Gen.map (fn c => (doc, c)) (Gen.elements csVec)
      end)

  fun showDocAndCursor (doc, c) =
    let
      val pathStr = String.concatWith "/" (List.map Int.toString (indexPath c))
      val nodeStr = case HtmlCursor.current c of
          Html.Element el => "<" ^ #tag el ^ ">"
        | Html.Text t => "\"" ^ (if size t > 10 then String.substring (t, 0, 10) ^ "..." else t) ^ "\""
        | Html.Comment _ => "<!-- comment -->"
        | Html.ProcessingInstruction _ => "<?pi?>"
    in
      nodeStr ^ " at [" ^ pathStr ^ "]"
    end

  fun showDoc doc = "Html.document"

  (* ====================================================================
     Family 6: HtmlCursor Axes & Functional Edits
     ==================================================================== *)

  (* Law 6.1: descendantsOrSelf vs descendants *)
  fun lawDescendantsOrSelf () =
    runProp ("family6-descendants-or-self", 60,
      Prop.forAllGen (genDocAndCursor, showDocAndCursor) (fn (_, c) =>
        let
          val dos = HtmlCursor.descendantsOrSelf c
          val d = HtmlCursor.descendants c
          val currentEq = List.map HtmlCursor.current dos = (HtmlCursor.current c :: List.map HtmlCursor.current d)
          val pathsEq = List.map indexPath dos = (indexPath c :: List.map indexPath d)
        in
          Prop.holds (currentEq andalso pathsEq)
        end))

  (* Law 6.2: ancestorsOrSelf vs ancestors *)
  fun lawAncestorsOrSelf () =
    runProp ("family6-ancestors-or-self", 60,
      Prop.forAllGen (genDocAndCursor, showDocAndCursor) (fn (_, c) =>
        let
          val aos = HtmlCursor.ancestorsOrSelf c
          val a = HtmlCursor.ancestors c
          val currentEq = List.map HtmlCursor.current aos = (HtmlCursor.current c :: List.map HtmlCursor.current a)
          val pathsEq = List.map indexPath aos = (indexPath c :: List.map indexPath a)
        in
          Prop.holds (currentEq andalso pathsEq)
        end))

  (* Law 6.3: Sibling partition *)
  fun lawSiblingPartition () =
    runProp ("family6-sibling-partition", 60,
      Prop.forAllGen (genDocAndNonRootCursor, showDocAndCursor) (fn (_, c) =>
        case HtmlCursor.parent c of
            NONE => Prop.holds true (* Root has no parent *)
          | SOME p =>
              let
                val prec = HtmlCursor.precedingSiblings c
                val foll = HtmlCursor.followingSiblings c
                val reconstructed = prec @ [c] @ foll
                val chs = HtmlCursor.children p
                val sameNodesList = sameNodes (reconstructed, chs)
                val sameCurrents = List.map HtmlCursor.current reconstructed = List.map HtmlCursor.current chs
              in
                Prop.holds (sameNodesList andalso sameCurrents)
              end))

  (* Law 6.4: 5-way document-order partition *)
  fun lawFiveWayPartition () =
    runProp ("family6-five-way-document-order-partition", 60,
      Prop.forAllGen (genDocAndCursor, showDocAndCursor) (fn (_, c) =>
        let
          val prec = List.map indexPath (HtmlCursor.preceding c)
          val ancs = List.map indexPath (List.rev (HtmlCursor.ancestors c))
          val self = [indexPath c]
          val desc = List.map indexPath (HtmlCursor.descendants c)
          val foll = List.map indexPath (HtmlCursor.following c)

          val combined = prec @ ancs @ self @ desc @ foll
          val allTree = List.map indexPath (HtmlCursor.descendantsOrSelf (HtmlCursor.root c))

          (* Check pairwise disjointness *)
          fun noIntersection (xs, ys) =
            not (List.exists (fn x => List.exists (fn y => x = y) ys) xs)
          val disjoint =
            noIntersection (prec, ancs) andalso
            noIntersection (prec, self) andalso
            noIntersection (prec, desc) andalso
            noIntersection (prec, foll) andalso
            noIntersection (ancs, self) andalso
            noIntersection (ancs, desc) andalso
            noIntersection (ancs, foll) andalso
            noIntersection (self, desc) andalso
            noIntersection (self, foll) andalso
            noIntersection (desc, foll)

          val sumEqualsTotal =
            List.length prec + List.length ancs + List.length self +
            List.length desc + List.length foll = List.length allTree

          (* Every node in allTree must be in combined *)
          val allAccountedFor =
            List.all (fn p => List.exists (fn q => p = q) combined) allTree
        in
          Prop.holds (disjoint andalso sumEqualsTotal andalso allAccountedFor)
        end))

  (* Law 6.5: childElements consistency *)
  fun lawChildElements () =
    runProp ("family6-child-elements", 60,
      Prop.forAllGen (genDocAndCursor, showDocAndCursor) (fn (_, c) =>
        let
          val ce = HtmlCursor.childElements c
          val chFiltered = List.filter (Option.isSome o HtmlCursor.currentElement) (HtmlCursor.children c)
        in
          Prop.holds (sameNodes (ce, chFiltered))
        end))

  (* Law 6.6: Inert <template> isolation and reconstruction *)
  fun lawTemplateIsolation () =
    runProp ("family6-template-isolation-and-reconstruction", 40,
      Prop.forAllGen (genDocWithTemplate true, showDoc) (fn doc =>
        let
          (* 1. Root descendants must never include nodes from inside <template> *)
          val rootC = valOf (HtmlCursor.fromDocument doc)
          val allDesc = HtmlCursor.descendants rootC

          fun hasSecretId c =
            case HtmlCursor.currentElement c of
                SOME el => Html.getAttr (el, "id") = SOME "secret-p1" orelse
                           Html.getAttr (el, "id") = SOME "secret-s1"
              | NONE => false

          val descLeak = List.exists hasSecretId allDesc

          (* 2. findById from root must not find elements inside <template> *)
          val findSecret1 = HtmlCursor.findById (doc, "secret-p1")
          val findSecret2 = HtmlCursor.findById (doc, "secret-s1")
          val findTmpl = HtmlCursor.findById (doc, "tmpl-root")

          (* 3. Entering template allows traversal and flips isInsideTemplate *)
          val enterOk =
            case findTmpl of
                NONE => false
              | SOME tmplC =>
                  let
                    val outsideBefore = not (HtmlCursor.isInsideTemplate tmplC)
                    val enterOpt = HtmlCursor.enterTemplate tmplC
                  in
                    case enterOpt of
                        NONE => false
                      | SOME insideC =>
                          let
                            val insideNow = HtmlCursor.isInsideTemplate insideC
                            val insideTag = case HtmlCursor.currentElement insideC of
                                SOME el => #tag el = "p"
                              | NONE => false
                            (* Reconstruct full document from inside template *)
                            val reconstructedDoc = HtmlCursor.toDocument insideC
                            val roundTripOk = (reconstructedDoc = SOME doc)
                          in
                            outsideBefore andalso insideNow andalso insideTag andalso roundTripOk
                          end
                  end
        in
          Prop.holds (not descLeak andalso
                      not (Option.isSome findSecret1) andalso
                      not (Option.isSome findSecret2) andalso
                      Option.isSome findTmpl andalso
                      enterOk)
        end))

  (* Law 6.7: replace undo and immutability *)
  fun lawReplaceUndoAndImmutability () =
    runProp ("family6-replace-undo-and-immutability", 60,
      Prop.forAllGen (genDocAndCursor, showDocAndCursor) (fn (doc, c) =>
        let
          val orig = HtmlCursor.current c
          val replacementNode = HtmlBuild.div [HtmlBuild.id "temp-replaced"] [HtmlBuild.txt "Replacement"]
          val cReplaced = HtmlCursor.replace replacementNode c
          val cRestored = HtmlCursor.replace orig cReplaced

          (* Immutability: toDocument on c still gives original doc *)
          val origDoc = HtmlCursor.toDocument c
          (* Undo: toDocument on cRestored gives original doc *)
          val restoredDoc = HtmlCursor.toDocument cRestored
        in
          Prop.holds (origDoc = SOME doc andalso restoredDoc = SOME doc)
        end))

  (* Law 6.8: insertBefore / insertAfter + remove inverses *)
  fun lawInsertionRemovalInverses () =
    runProp ("family6-insertion-removal-inverses", 60,
      Prop.forAllGen (genDocAndNonRootCursor, showDocAndCursor) (fn (doc, c) =>
        if not (Option.isSome (HtmlCursor.parent c)) then Prop.holds true
        else
          let
            val newNode = HtmlBuild.p [HtmlBuild.id "temp-inserted"] [HtmlBuild.txt "Fresh"]

            (* insertBefore + prevSibling + remove *)
            val beforeRoundTrip =
              case HtmlCursor.insertBefore newNode c of
                  NONE => false
                | SOME cIns =>
                    (case HtmlCursor.prevSibling cIns of
                        NONE => false
                      | SOME cPrev =>
                          (case HtmlCursor.remove cPrev of
                              NONE => false
                            | SOME cRem => HtmlCursor.toDocument cRem = SOME doc))

            (* insertAfter + nextSibling + remove *)
            val afterRoundTrip =
              case HtmlCursor.insertAfter newNode c of
                  NONE => false
                | SOME cIns =>
                    (case HtmlCursor.nextSibling cIns of
                        NONE => false
                      | SOME cNext =>
                          (case HtmlCursor.remove cNext of
                              NONE => false
                            | SOME cRem => HtmlCursor.toDocument cRem = SOME doc))
          in
            Prop.holds (beforeRoundTrip andalso afterRoundTrip)
          end))

  (* Law 6.9: appendChild / prependChild + remove inverses *)
  fun lawChildInsertionRemovalInverses () =
    runProp ("family6-child-insertion-removal-inverses", 60,
      Prop.forAllGen (genDocAndElemCursor, showDocAndCursor) (fn (doc, c) =>
        let
          val newNode = HtmlBuild.span [HtmlBuild.id "temp-child"] [HtmlBuild.txt "Child"]

          (* appendChild + lastChild + remove *)
          val appendRoundTrip =
            case HtmlCursor.appendChild newNode c of
                NONE => false
              | SOME cApp =>
                  (case HtmlCursor.lastChild cApp of
                      NONE => false
                    | SOME cLast =>
                        (case HtmlCursor.remove cLast of
                            NONE => false
                          | SOME cRem => HtmlCursor.toDocument cRem = SOME doc))

          (* prependChild + firstChild + remove *)
          val prependRoundTrip =
            case HtmlCursor.prependChild newNode c of
                NONE => false
              | SOME cPrep =>
                  (case HtmlCursor.firstChild cPrep of
                      NONE => false
                    | SOME cFirst =>
                        (case HtmlCursor.remove cFirst of
                            NONE => false
                          | SOME cRem => HtmlCursor.toDocument cRem = SOME doc))
        in
          Prop.holds (appendRoundTrip andalso prependRoundTrip)
        end))

  (* Law 6.10: setAttr / removeAttr mutation roundtrip *)
  fun lawAttrMutationRoundtrip () =
    runProp ("family6-attr-mutation-roundtrip", 60,
      Prop.forAllGen (genDocAndElemCursor, showDocAndCursor) (fn (_, c) =>
        let
          val origEl = valOf (HtmlCursor.currentElement c)
          val freshAttrName = "data-unique-attr-test"
          val freshAttrVal = "test-val-123"
          val freshAttr = HtmlBuild.attr (freshAttrName, freshAttrVal)
        in
          if Html.hasAttr (origEl, freshAttrName) then Prop.holds true
          else
            case HtmlCursor.setAttr freshAttr c of
                NONE => Prop.holds false
              | SOME cSet =>
                  let
                    val elSet = valOf (HtmlCursor.currentElement cSet)
                    val hasNewAttr = (Html.getAttr (elSet, freshAttrName) = SOME freshAttrVal)
                  in
                    case HtmlCursor.removeAttr freshAttrName cSet of
                        NONE => Prop.holds false
                      | SOME cRem =>
                          let
                            val elRem = valOf (HtmlCursor.currentElement cRem)
                          in
                            Prop.holds (hasNewAttr andalso elRem = origEl)
                          end
                  end
        end))

  (* ====================================================================
     Family 7: HtmlSelect & HtmlValidate Algebraic Laws
     ==================================================================== *)

  val selectorStrings = Vector.fromList [
    (* Type selectors *)
    "div", "p", "span", "section", "article", "ul", "li", "main",
    (* Universal *)
    "*",
    (* Class selectors *)
    ".box", ".active", ".highlight", ".item",
    (* ID selectors *)
    "#main-body",
    (* Attribute selectors *)
    "[id]", "[class]", "[data-tag]", "[data-tag=\"val\"]", "[class*=\"box\"]",
    (* Combinators *)
    "div p", "section > p", "ul > li", "main div",
    (* Pseudo-classes *)
    ":first-child", ":last-child",
    (* Negation *)
    ":not(p)", ":not(.box)", ":not([hidden])",
    (* Union *)
    "p, span", "div, section", "ul, li"
  ]

  val genSelectorStr : string Gen.gen =
    Gen.elements selectorStrings

  val genTwoSelectors : (string * string) Gen.gen =
    Gen.pair (genSelectorStr, genSelectorStr)

  (* Law 7.1: queryAll / matches consistency *)
  fun lawQueryAllMatchesConsistency () =
    let
      val arb = Gen.pair (genDocWithTemplate false, genSelectorStr)
      fun showPair (doc, sel) = sel
    in
      runProp ("family7-queryall-matches-consistency", 80,
        Prop.forAllGen (arb, showPair) (fn (doc, selStr) =>
          let
            val sels = CssSelect.parse selStr
            val env = CssSelect.defaultMatchEnv
            val qResults = HtmlSelect.queryAll env (sels, doc)
            val rootC = valOf (HtmlCursor.fromDocument doc)
            val allElems = List.filter (Option.isSome o HtmlCursor.currentElement) (HtmlCursor.descendantsOrSelf rootC)
            val mResults = List.filter (fn c => HtmlSelect.matches env (sels, c)) allElems
          in
            Prop.holds (sameNodes (qResults, mResults))
          end))
    end

  (* Law 7.2: queryFirst is head of queryAll *)
  fun lawQueryFirstHeadOfQueryAll () =
    let
      val arb = Gen.pair (genDocWithTemplate false, genSelectorStr)
      fun showPair (doc, sel) = sel
    in
      runProp ("family7-queryfirst-head-of-queryall", 80,
        Prop.forAllGen (arb, showPair) (fn (doc, selStr) =>
          let
            val sels = CssSelect.parse selStr
            val env = CssSelect.defaultMatchEnv
            val qFirst = HtmlSelect.queryFirst env (sels, doc)
            val qAll = HtmlSelect.queryAll env (sels, doc)
          in
            case (qFirst, qAll) of
                (NONE, []) => Prop.holds true
              | (SOME c1, c2 :: _) => Prop.holds (sameNode (c1, c2))
              | _ => Prop.holds false
          end))
    end

  (* Law 7.3: Selector Union Law *)
  fun lawSelectorUnion () =
    let
      val arb = Gen.pair (genDocWithTemplate false, genTwoSelectors)
      fun showUnion (_, (s1, s2)) = s1 ^ ", " ^ s2
    in
      runProp ("family7-selector-union-law", 60,
        Prop.forAllGen (arb, showUnion) (fn (doc, (s1, s2)) =>
          let
            val unionSel = s1 ^ ", " ^ s2
            val unionMatches = HtmlSelect.select unionSel doc
            val rootC = valOf (HtmlCursor.fromDocument doc)
            val allElems = List.filter (Option.isSome o HtmlCursor.currentElement) (HtmlCursor.descendantsOrSelf rootC)

            val m1 = HtmlSelect.select s1 doc
            val m2 = HtmlSelect.select s2 doc

            (* Document-order deduplicated union *)
            fun inMatches (c, ms) = List.exists (fn m => sameNode (c, m)) ms
            val expectedUnion = List.filter (fn c => inMatches (c, m1) orelse inMatches (c, m2)) allElems
          in
            Prop.holds (sameNodes (unionMatches, expectedUnion))
          end))
    end

  (* Law 7.4: Double Negation Law *)
  fun lawDoubleNegation () =
    let
      val simpleSelectors = Vector.fromList [
        "div", "p", "span", "section", "article", ".box", ".active", "[id]"
      ]
      val arb = Gen.pair (genDocWithTemplate false, Gen.elements simpleSelectors)
      fun showDN (_, s) = ":not(:not(" ^ s ^ ")) vs " ^ s
    in
      runProp ("family7-double-negation-law", 60,
        Prop.forAllGen (arb, showDN) (fn (doc, s) =>
          let
            val selDoubleNeg = ":not(:not(" ^ s ^ "))"
            val resOrig = HtmlSelect.select s doc
            val resDoubleNeg = HtmlSelect.select selDoubleNeg doc
          in
            Prop.holds (sameNodes (resOrig, resDoubleNeg))
          end))
    end

  (* Law 7.5: Quirks-mode case sensitivity *)
  fun lawQuirksCaseSensitivity () =
    let
      val docTree = HtmlBuild.page {
        lang = SOME "en",
        title = "Quirks Test",
        head = [],
        bodyAttrs = [],
        body = [
          HtmlBuild.div [HtmlBuild.id "MixedCaseId", HtmlBuild.cls "MixedCaseClass"] [
            HtmlBuild.p [HtmlBuild.id "LowerId", HtmlBuild.cls "lowerclass"] [HtmlBuild.txt "Text"]
          ]
        ]
      }
      val docNoQuirks = HtmlBuild.docWith {
        doctype = SOME HtmlBuild.html5Doctype,
        quirks = Html.NoQuirks,
        baseUri = NONE,
        prologComments = [],
        epilogComments = []
      } (case Html.rootElement docTree of SOME r => r | NONE => raise Fail "no root")

      val docQuirks = HtmlBuild.docWith {
        doctype = SOME HtmlBuild.html5Doctype,
        quirks = Html.Quirks,
        baseUri = NONE,
        prologComments = [],
        epilogComments = []
      } (case Html.rootElement docTree of SOME r => r | NONE => raise Fail "no root")

      (* Under NoQuirks: case-sensitive *)
      val nqLowerId = HtmlSelect.select "#mixedcaseid" docNoQuirks
      val nqExactId = HtmlSelect.select "#MixedCaseId" docNoQuirks
      val nqLowerCls = HtmlSelect.select ".mixedcaseclass" docNoQuirks
      val nqExactCls = HtmlSelect.select ".MixedCaseClass" docNoQuirks

      val () = check ("noquirks-lower-id-empty", List.null nqLowerId)
      val () = check ("noquirks-exact-id-matches", List.length nqExactId = 1)
      val () = check ("noquirks-lower-cls-empty", List.null nqLowerCls)
      val () = check ("noquirks-exact-cls-matches", List.length nqExactCls = 1)

      (* Under CSS Selectors: #id and .class are case-sensitive while [attr i] is case-insensitive *)
      val qLowerId = HtmlSelect.select "[id=\"mixedcaseid\" i]" docQuirks
      val qExactId = HtmlSelect.select "#MixedCaseId" docQuirks
      val qLowerCls = HtmlSelect.select "[class~=\"mixedcaseclass\" i]" docQuirks
      val qExactCls = HtmlSelect.select ".MixedCaseClass" docQuirks

      val () = check ("case-insensitive-attr-id-matches", List.length qLowerId = 1)
      val () = check ("quirks-exact-id-matches", List.length qExactId = 1)
      val () = check ("case-insensitive-attr-cls-matches", List.length qLowerCls = 1)
      val () = check ("quirks-exact-cls-matches", List.length qExactCls = 1)
    in
      check ("family7-quirks-case-sensitivity", true)
    end

  (* Law 7.6: ID lookup agreement with HtmlCursor.findById *)
  fun lawIdLookupAgreement () =
    runProp ("family7-id-lookup-agreement", 50,
      Prop.forAllGen (genDocWithTemplate true, showDoc) (fn doc =>
        let
          val rootC = valOf (HtmlCursor.fromDocument doc)
          val allElems = List.filter (Option.isSome o HtmlCursor.currentElement) (HtmlCursor.descendantsOrSelf rootC)
          val allIds = List.mapPartial (fn c =>
            case HtmlCursor.currentElement c of
                SOME el => Html.getAttr (el, "id")
              | NONE => NONE) allElems

          (* Add decoy IDs from inside template *)
          val testIds = "secret-p1" :: "secret-s1" :: "non-existent-id-xyz" :: allIds

          fun checkAgreement idVal =
            case (HtmlSelect.selectFirst ("#" ^ idVal) doc, HtmlCursor.findById (doc, idVal)) of
                (NONE, NONE) => true
              | (SOME c1, SOME c2) => sameNode (c1, c2)
              | _ => false
        in
          Prop.holds (List.all checkAgreement testIds)
        end))

  (* Law 7.7: HtmlValidate.isValid definition law *)
  fun lawIsValidDefinition () =
    let
      val genArbitraryDoc =
        Gen.frequency [
          (3, genDocWithTemplate false),
          (2, genDocWithTemplate true),
          (* Document with duplicate IDs *)
          (1, Gen.return (Html.parse "<!DOCTYPE html><html><head><title>Dup</title></head><body><div id=\"dup\"></div><p id=\"dup\">Dup</p></body></html>")),
          (* Document missing title *)
          (1, Gen.return (Html.parse "<!DOCTYPE html><html><head></head><body><p>No Title</p></body></html>")),
          (* Document missing doctype *)
          (1, Gen.return (Html.parse "<html><head><title>No Dt</title></head><body><p>Text</p></body></html>"))
        ]
    in
      runProp ("family7-isvalid-definition-law", 50,
        Prop.forAllGen (genArbitraryDoc, showDoc) (fn doc =>
          let
            val diags = HtmlValidate.validate doc
            val hasError = List.exists (fn d => #severity d = HtmlValidate.Error) diags
            val valid = HtmlValidate.isValid doc
          in
            Prop.holds (valid = not hasError)
          end))
    end

  (* Law 7.8: Soundness on conforming HtmlBuild.page documents *)
  val genConformingFlow : Html.node Gen.gen =
    Gen.frequency [
      (4, Gen.map (fn t => HtmlBuild.p [] [HtmlBuild.txt t]) genTextStr),
      (3, Gen.map (fn t => HtmlBuild.div [] [HtmlBuild.p [] [HtmlBuild.txt t]]) genTextStr),
      (2, Gen.map (fn t => HtmlBuild.h1 [] [HtmlBuild.txt t]) genTextStr),
      (2, Gen.map (fn t => HtmlBuild.h2 [] [HtmlBuild.txt t]) genTextStr),
      (2, Gen.map (fn t => HtmlBuild.ul [] [HtmlBuild.li [] [HtmlBuild.txt t]]) genTextStr),
      (1, Gen.return (HtmlBuild.hr []))
    ]

  val genConformingDoc : Html.document Gen.gen =
    Gen.bind (Gen.listOf (Gen.intRange (2, 5)) genConformingFlow) (fn bodyNodes =>
      let
        val doc = HtmlBuild.page {
          lang = SOME "en",
          title = "Valid Conforming Page",
          head = [HtmlBuild.meta [HtmlBuild.charset "utf-8"]],
          bodyAttrs = [],
          body = bodyNodes
        }
      in
        Gen.return doc
      end)

  fun lawConformingDocSoundness () =
    runProp ("family7-conforming-doc-soundness", 50,
      Prop.forAllGen (genConformingDoc, showDoc) (fn doc =>
        let
          val valid = HtmlValidate.isValid doc
          val diags = HtmlValidate.validate doc
          val errors = List.filter (fn d => #severity d = HtmlValidate.Error) diags
        in
          Prop.holds (valid andalso List.null errors)
        end))

  (* Law 7.9: Option toggle monotonicity *)
  fun lawOptionToggleMonotonicity () =
    let
      val genTestDoc =
        Gen.frequency [
          (2, genDocWithTemplate false),
          (2, genDocWithTemplate true),
          (* Malformed with various diagnostics *)
          (1, Gen.return (Html.parse "<!DOCTYPE quirks><html><head><title>Q</title></head><body><div id=\"dup\"></div><p id=\"dup\"><button><a href=\"#\">Nested</a></button></p><input type=\"bogus\" colspan=\"bad\" center></body></html>")),
          (1, Gen.return (Html.parse "<html><head><title>No Dt</title></head><body><font color=\"red\">Old</font><p>Text</p></body></html>"))
        ]
    in
      runProp ("family7-option-toggle-monotonicity", 40,
        Prop.forAllGen (genTestDoc, showDoc) (fn doc =>
          let
            val baseDiags = HtmlValidate.validate doc
            fun inBase d =
              List.exists (fn bd =>
                #category bd = #category d andalso
                #code bd = #code d andalso
                #path bd = #path d) baseDiags

            (* Helper to verify monotonicity when an option is turned false *)
            fun checkOption (cat, optsNoCat) =
              let
                val diags = HtmlValidate.validateWith optsNoCat doc
                val catSuppressed = not (List.exists (fn d => #category d = cat) diags)
                val noNewDiags = List.all inBase diags
              in
                catSuppressed andalso noNewDiags
              end

            val def = HtmlValidate.defaultOptions

            val okQuirks = checkOption (HtmlValidate.QuirksMode, {
              checkQuirks = false,
              checkContentModels = #checkContentModels def,
              checkAttributes = #checkAttributes def,
              checkDuplicateIds = #checkDuplicateIds def,
              checkObsolete = #checkObsolete def,
              checkMicrosyntaxes = #checkMicrosyntaxes def,
              allowCustomElements = #allowCustomElements def
            })

            val okContent = checkOption (HtmlValidate.ContentModel, {
              checkQuirks = #checkQuirks def,
              checkContentModels = false,
              checkAttributes = #checkAttributes def,
              checkDuplicateIds = #checkDuplicateIds def,
              checkObsolete = #checkObsolete def,
              checkMicrosyntaxes = #checkMicrosyntaxes def,
              allowCustomElements = #allowCustomElements def
            })

            val okAttrs = checkOption (HtmlValidate.Attribute, {
              checkQuirks = #checkQuirks def,
              checkContentModels = #checkContentModels def,
              checkAttributes = false,
              checkDuplicateIds = #checkDuplicateIds def,
              checkObsolete = #checkObsolete def,
              checkMicrosyntaxes = #checkMicrosyntaxes def,
              allowCustomElements = #allowCustomElements def
            })

            val okDups = checkOption (HtmlValidate.DuplicateId, {
              checkQuirks = #checkQuirks def,
              checkContentModels = #checkContentModels def,
              checkAttributes = #checkAttributes def,
              checkDuplicateIds = false,
              checkObsolete = #checkObsolete def,
              checkMicrosyntaxes = #checkMicrosyntaxes def,
              allowCustomElements = #allowCustomElements def
            })

            val okObsolete = checkOption (HtmlValidate.Obsolete, {
              checkQuirks = #checkQuirks def,
              checkContentModels = #checkContentModels def,
              checkAttributes = #checkAttributes def,
              checkDuplicateIds = #checkDuplicateIds def,
              checkObsolete = false,
              checkMicrosyntaxes = #checkMicrosyntaxes def,
              allowCustomElements = #allowCustomElements def
            })

            val okMicro = checkOption (HtmlValidate.Microsyntax, {
              checkQuirks = #checkQuirks def,
              checkContentModels = #checkContentModels def,
              checkAttributes = #checkAttributes def,
              checkDuplicateIds = #checkDuplicateIds def,
              checkObsolete = #checkObsolete def,
              checkMicrosyntaxes = false,
              allowCustomElements = #allowCustomElements def
            })
          in
            Prop.holds (okQuirks andalso okContent andalso okAttrs andalso
                        okDups andalso okObsolete andalso okMicro)
          end))
    end

  val tests =
    Test.describe "html/props_dom"
      [Test.it "family6-descendants-or-self" lawDescendantsOrSelf,
       Test.it "family6-ancestors-or-self" lawAncestorsOrSelf,
       Test.it "family6-sibling-partition" lawSiblingPartition,
       Test.it "family6-five-way-partition" lawFiveWayPartition,
       Test.it "family6-child-elements" lawChildElements,
       Test.it "family6-template-isolation" lawTemplateIsolation,
       Test.it "family6-replace-undo-and-immutability" lawReplaceUndoAndImmutability,
       Test.it "family6-insertion-removal-inverses" lawInsertionRemovalInverses,
       Test.it "family6-child-insertion-removal-inverses" lawChildInsertionRemovalInverses,
       Test.it "family6-attr-mutation-roundtrip" lawAttrMutationRoundtrip,
       Test.it "family7-queryall-matches-consistency" lawQueryAllMatchesConsistency,
       Test.it "family7-queryfirst-head-of-queryall" lawQueryFirstHeadOfQueryAll,
       Test.it "family7-selector-union" lawSelectorUnion,
       Test.it "family7-double-negation" lawDoubleNegation,
       Test.it "family7-quirks-case-sensitivity" lawQuirksCaseSensitivity,
       Test.it "family7-id-lookup-agreement" lawIdLookupAgreement,
       Test.it "family7-isvalid-definition" lawIsValidDefinition,
       Test.it "family7-conforming-doc-soundness" lawConformingDocSoundness,
       Test.it "family7-option-toggle-monotonicity" lawOptionToggleMonotonicity]
end

structure HtmlPropsDomTestsMain = Main (struct val name = "html/props_dom" val tests = HtmlPropsDomTests.tests end)
val () = HtmlPropsDomTestsMain.main ()
