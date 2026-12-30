(* Pure-SML DMG PMML 4.4 XML exporter (`xmlns="http://www.dmg.org/PMML-4_4"`,
   `version="4.4"`) built over `lib/xml`.

   Implements: ML_PMML *)
structure MlPmml :> ML_PMML =
struct
  val pmmlNamespace : string = "http://www.dmg.org/PMML-4_4"
  val pmmlVersion : string = "4.4"

  val pmmlNs = XmlBuild.ns {prefix = NONE, uri = pmmlNamespace}

  val pmmlWriteConfig : Xml.write_config = {
    writeXmlDecl = true,
    emptyElementSyntax = true,
    escapeNonAscii = true
  }

  (* ---- Formatting & Schema Helpers ---- *)

  fun fmtReal (x : real) : string =
    if not (Real.isFinite x) then
      MlError.fail (MlError.NonFiniteInput, "PMML export encountered non-finite real value")
    else if Real.== (x, 0.0) then "0"
    else
      String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 17)) x)

  fun fmtInt (i : int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int.toString i)

  fun fmtInt64 (i : Int64.int) : string =
    String.map (fn #"~" => #"-" | c => c) (Int64.toString i)

  fun validateXmlString (label : string, s : string) : unit =
    let
      val n = String.size s
      fun byteAt i = Char.ord (String.sub (s, i))
      fun isCont b = b >= 0x80 andalso b <= 0xBF
      fun loop i =
        if i >= n then ()
        else
          let val b0 = byteAt i
          in
            if b0 < 0x80 then
              if XmlName.isChar (XmlName.V1_0, b0) then loop (i + 1)
              else MlError.fail (MlError.InvalidInput,
                     label ^ " contains illegal XML 1.0 character U+" ^ Int.fmt StringCvt.HEX b0)
            else if b0 >= 0xC2 andalso b0 <= 0xDF then
              if i + 1 >= n then
                MlError.fail (MlError.InvalidInput, label ^ " contains truncated UTF-8 sequence")
              else
                let val b1 = byteAt (i + 1)
                in
                  if not (isCont b1) then
                    MlError.fail (MlError.InvalidInput, label ^ " contains invalid UTF-8 sequence")
                  else
                    let val cp = (b0 - 0xC0) * 64 + (b1 - 0x80)
                    in
                      if XmlName.isChar (XmlName.V1_0, cp) then loop (i + 2)
                      else MlError.fail (MlError.InvalidInput,
                             label ^ " contains illegal XML 1.0 character U+" ^ Int.fmt StringCvt.HEX cp)
                    end
                end
            else if b0 >= 0xE0 andalso b0 <= 0xEF then
              if i + 2 >= n then
                MlError.fail (MlError.InvalidInput, label ^ " contains truncated UTF-8 sequence")
              else
                let
                  val b1 = byteAt (i + 1)
                  val b2 = byteAt (i + 2)
                in
                  if not (isCont b1 andalso isCont b2)
                     orelse (b0 = 0xE0 andalso b1 < 0xA0)
                     orelse (b0 = 0xED andalso b1 >= 0xA0) then
                    MlError.fail (MlError.InvalidInput, label ^ " contains invalid UTF-8 sequence")
                  else
                    let val cp = ((b0 - 0xE0) * 64 + (b1 - 0x80)) * 64 + (b2 - 0x80)
                    in
                      if XmlName.isChar (XmlName.V1_0, cp) then loop (i + 3)
                      else MlError.fail (MlError.InvalidInput,
                             label ^ " contains illegal XML 1.0 character U+" ^ Int.fmt StringCvt.HEX cp)
                    end
                end
            else if b0 >= 0xF0 andalso b0 <= 0xF4 then
              if i + 3 >= n then
                MlError.fail (MlError.InvalidInput, label ^ " contains truncated UTF-8 sequence")
              else
                let
                  val b1 = byteAt (i + 1)
                  val b2 = byteAt (i + 2)
                  val b3 = byteAt (i + 3)
                in
                  if not (isCont b1 andalso isCont b2 andalso isCont b3)
                     orelse (b0 = 0xF0 andalso b1 < 0x90)
                     orelse (b0 = 0xF4 andalso b1 >= 0x90) then
                    MlError.fail (MlError.InvalidInput, label ^ " contains invalid UTF-8 sequence")
                  else
                    let val cp = (((b0 - 0xF0) * 64 + (b1 - 0x80)) * 64 + (b2 - 0x80)) * 64 + (b3 - 0x80)
                    in
                      if XmlName.isChar (XmlName.V1_0, cp) then loop (i + 4)
                      else MlError.fail (MlError.InvalidInput,
                             label ^ " contains illegal XML 1.0 character U+" ^ Int.fmt StringCvt.HEX cp)
                    end
                end
            else
              MlError.fail (MlError.InvalidInput, label ^ " contains invalid UTF-8 byte")
          end
    in
      loop 0
    end

  fun resolveFeatureNames (p : int, opt : string vector option) : string vector =
    case opt of
      NONE => Vector.tabulate (p, fn j => "x" ^ Int.toString j)
    | SOME names =>
        if Vector.length names <> p then
          MlError.fail (MlError.ShapeMismatch,
            "featureNames length (" ^ Int.toString (Vector.length names) ^
            ") does not match nFeatures (" ^ Int.toString p ^ ")")
        else
          let
            val _ = Vector.foldl (fn (nm, seen) =>
              if String.size nm = 0 then
                MlError.fail (MlError.InvalidInput, "featureNames cannot contain empty string")
              else
                let
                  val () = validateXmlString ("featureName", nm)
                in
                  if StringSet.member (seen, nm) then
                    MlError.fail (MlError.InvalidInput, "duplicate featureName '" ^ nm ^ "'")
                  else StringSet.add (seen, nm)
                end) StringSet.empty names
          in
            names
          end

  fun resolveTargetName (opt : string option) : string =
    case opt of
      NONE => "target"
    | SOME nm =>
        if String.size nm = 0 then
          MlError.fail (MlError.InvalidInput, "targetName cannot be empty")
        else
          (validateXmlString ("targetName", nm); nm)

  fun resolveFeatureAndTargetNames (p : int, fOpt : string vector option, tOpt : string option)
      : string vector * string =
    let
      val fNames = resolveFeatureNames (p, fOpt)
      val tName = resolveTargetName tOpt
      val () = Vector.app (fn fnm =>
        if fnm = tName then
          MlError.fail (MlError.InvalidInput,
            "targetName '" ^ tName ^ "' collides with featureName")
        else ()) fNames
    in
      (fNames, tName)
    end

  fun freshFieldName (base : string, used : StringSet.set) : string =
    if not (StringSet.member (used, base)) then base
    else
      let
        fun lp i =
          let val cand = base ^ "_" ^ Int.toString i
          in if StringSet.member (used, cand) then lp (i + 1) else cand end
      in
        lp 0
      end

  fun pEl name attrs children = #node pmmlNs name attrs children
  fun pRootEl name attrs children = #el pmmlNs name attrs children
  fun attr (k, v) = XmlBuild.attr (k, v)

  fun buildHeader () : Xml.node =
    pEl "Header"
      [attr ("copyright", "Rune ML"),
       attr ("description", "DMG PMML 4.4 exported by Rune MlPmml")]
      [pEl "Application" [attr ("name", "Rune ML"), attr ("version", "1.0")] []]

  fun buildMiningSchema (featNames : string vector, targetOpt : string option) : Xml.node =
    let
      val featFields =
        List.tabulate (Vector.length featNames, fn j =>
          pEl "MiningField" [attr ("name", Vector.sub (featNames, j)), attr ("usageType", "active")] [])
      val allFields =
        case targetOpt of
          NONE => featFields
        | SOME tName =>
            featFields @ [pEl "MiningField" [attr ("name", tName), attr ("usageType", "target")] []]
    in
      pEl "MiningSchema" [] allFields
    end

  fun buildDataDictionaryReg (featNames : string vector, targetName : string) : Xml.node =
    let
      val p = Vector.length featNames
      val fNodes =
        List.tabulate (p, fn j =>
          pEl "DataField" [attr ("name", Vector.sub (featNames, j)),
                           attr ("optype", "continuous"),
                           attr ("dataType", "double")] [])
      val tNode =
        pEl "DataField" [attr ("name", targetName),
                         attr ("optype", "continuous"),
                         attr ("dataType", "double")] []
    in
      pEl "DataDictionary" [attr ("numberOfFields", Int.toString (p + 1))] (fNodes @ [tNode])
    end

  fun buildDataDictionaryClass (featNames : string vector, targetName : string, classes : Tensor.i64) : Xml.node =
    let
      val p = Vector.length featNames
      val cv = Tensor.toVector classes
      val fNodes =
        List.tabulate (p, fn j =>
          pEl "DataField" [attr ("name", Vector.sub (featNames, j)),
                           attr ("optype", "continuous"),
                           attr ("dataType", "double")] [])
      val valNodes =
        List.tabulate (Vector.length cv, fn c =>
          pEl "Value" [attr ("value", fmtInt64 (Vector.sub (cv, c)))] [])
      val tNode =
        pEl "DataField" [attr ("name", targetName),
                         attr ("optype", "categorical"),
                         attr ("dataType", "integer")] valNodes
    in
      pEl "DataDictionary" [attr ("numberOfFields", Int.toString (p + 1))] (fNodes @ [tNode])
    end

  fun buildDataDictionaryCluster (featNames : string vector) : Xml.node =
    let
      val p = Vector.length featNames
      val fNodes =
        List.tabulate (p, fn j =>
          pEl "DataField" [attr ("name", Vector.sub (featNames, j)),
                           attr ("optype", "continuous"),
                           attr ("dataType", "double")] [])
    in
      pEl "DataDictionary" [attr ("numberOfFields", Int.toString p)] fNodes
    end

  fun wrapPmml (dictNode : Xml.node, modelNode : Xml.node) : Xml.document =
    let
      val root =
        pRootEl "PMML"
          [#decl pmmlNs, attr ("version", pmmlVersion)]
          [buildHeader (), dictNode, modelNode]
    in
      XmlBuild.doc root
    end

  (* ---- 1. LinearRegression ---- *)

  fun exportLinearRegression {featureNames, targetName} (model : MlLinear.linear_reg_model) : Xml.document =
    let
      val {coef, intercept} = MlLinear.linearRegParams model
      val (tCount, p, coefRv) =
        case Tensor.shape coef of
          [cols] => (1, cols, Tensor.toRealVector (Tensor.contiguous coef))
        | [rows, cols] => (rows, cols, Tensor.toRealVector (Tensor.contiguous coef))
        | _ => MlError.fail (MlError.ShapeMismatch, "invalid LinearRegression coef shape")
      val intRv = Tensor.toRealVector (Tensor.contiguous intercept)
      val () =
        if RealVector.length intRv <> tCount then
          MlError.fail (MlError.ShapeMismatch, "invalid LinearRegression intercept length")
        else ()
      val (fNames, tName) = resolveFeatureAndTargetNames (p, featureNames, targetName)
      val dict = buildDataDictionaryReg (fNames, tName)

      fun makeTable (rowIdx : int) : Xml.node =
        let
          val b = RealVector.sub (intRv, rowIdx)
          val base = rowIdx * p
          val preds =
            List.tabulate (p, fn j =>
              pEl "NumericPredictor" [
                attr ("name", Vector.sub (fNames, j)),
                attr ("exponent", "1"),
                attr ("coefficient", fmtReal (RealVector.sub (coefRv, base + j)))
              ] [])
        in
          pEl "RegressionTable" [attr ("intercept", fmtReal b)] preds
        end

      val modelNode =
        if tCount = 1 then
          pEl "RegressionModel"
            [attr ("functionName", "regression"), attr ("targetFieldName", tName)]
            [buildMiningSchema (fNames, SOME tName), makeTable 0]
        else
          let
            val segs =
              List.tabulate (tCount, fn r =>
                pEl "Segment" [attr ("id", "target_" ^ Int.toString r)] [
                  pEl "True" [] [],
                  pEl "RegressionModel"
                    [attr ("functionName", "regression"), attr ("targetFieldName", tName)]
                    [buildMiningSchema (fNames, SOME tName), makeTable r]
                ])
          in
            pEl "MiningModel"
              [attr ("functionName", "regression")]
              [buildMiningSchema (fNames, SOME tName),
               pEl "Segmentation" [attr ("multipleModelMethod", "selectAll")] segs]
          end
    in
      wrapPmml (dict, modelNode)
    end

  (* ---- 2. LogisticRegression ---- *)

  fun exportLogisticRegression {featureNames, targetName} (model : MlLinear.logistic_model) : Xml.document =
    let
      val {classes, coef, intercept, ...} = MlLinear.logisticParams model
      val k = Tensor.size classes
      val cv = Tensor.toVector classes
      val (rCoef, p) =
        case Tensor.shape coef of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "invalid LogisticRegression coef shape")
      val coefRv = Tensor.toRealVector (Tensor.contiguous coef)
      val intRv = Tensor.toRealVector (Tensor.contiguous intercept)
      val () =
        if RealVector.length intRv <> rCoef
           orelse (not (k = 2 andalso rCoef = 1) andalso rCoef <> k) then
          MlError.fail (MlError.ShapeMismatch, "invalid LogisticRegression coef/intercept shape")
        else ()
      val (fNames, tName) = resolveFeatureAndTargetNames (p, featureNames, targetName)
      val dict = buildDataDictionaryClass (fNames, tName, classes)

      fun makeTable (catVal : Int64.int, rowIdx : int) : Xml.node =
        let
          val b = RealVector.sub (intRv, rowIdx)
          val base = rowIdx * p
          val preds =
            List.tabulate (p, fn j =>
              pEl "NumericPredictor" [
                attr ("name", Vector.sub (fNames, j)),
                attr ("exponent", "1"),
                attr ("coefficient", fmtReal (RealVector.sub (coefRv, base + j)))
              ] [])
        in
          pEl "RegressionTable"
            [attr ("intercept", fmtReal b), attr ("targetCategory", fmtInt64 catVal)]
            preds
        end

      val (normMethod, tables) =
        if k = 2 andalso rCoef = 1 then
          ("logit",
           [makeTable (Vector.sub (cv, 1), 0),
            pEl "RegressionTable"
              [attr ("intercept", "0"), attr ("targetCategory", fmtInt64 (Vector.sub (cv, 0)))]
              []])
        else
          ("softmax",
           List.tabulate (k, fn c => makeTable (Vector.sub (cv, c), c)))

      val modelNode =
        pEl "RegressionModel"
          [attr ("functionName", "classification"),
           attr ("normalizationMethod", normMethod),
           attr ("targetFieldName", tName)]
          (buildMiningSchema (fNames, SOME tName) :: tables)
    in
      wrapPmml (dict, modelNode)
    end

  (* ---- 3 & 4. DecisionTree & RandomForest ---- *)

  fun buildCartTreeModel (fNames : string vector, tName : string, classes : Tensor.i64,
                          tree : MlTree.cart_tree) : Xml.node =
    let
      val maxDepth = #maxPmmlDepth MlError.defaultLimits
      val cv = Tensor.toVector classes
      val k = Vector.length cv
      val featV = #feature tree
      val thrV = #threshold tree
      val lcV = #leftChild tree
      val rcV = #rightChild tree
      val nSampV = #nNodeSamples tree
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value tree))

      fun buildNode (u : int, predNode : Xml.node, depth : int) : Xml.node =
        if depth > maxDepth then
          MlError.fail (MlError.LimitExceeded, "PMML tree depth exceeds maxPmmlDepth")
        else
          let
            val nSamp = Vector.sub (nSampV, u)
            val vBase = u * k
            fun bestClass (c, bc, bv) =
              if c >= k then Vector.sub (cv, bc)
              else
                let val v = RealVector.sub (valRv, vBase + c)
                in if v > bv then bestClass (c + 1, c, v) else bestClass (c + 1, bc, bv) end
            val scoreLbl = fmtInt64 (bestClass (1, 0, RealVector.sub (valRv, vBase)))
            val distNodes =
              List.tabulate (k, fn c =>
                pEl "ScoreDistribution" [
                  attr ("value", fmtInt64 (Vector.sub (cv, c))),
                  attr ("recordCount", fmtReal (RealVector.sub (valRv, vBase + c)))
                ] [])
            val lc = Vector.sub (lcV, u)
            val rc = Vector.sub (rcV, u)
            val children =
              if lc = ~1 then predNode :: distNodes
              else
                let
                  val fName = Vector.sub (fNames, Vector.sub (featV, u))
                  val thrStr = fmtReal (RealVector.sub (thrV, u))
                  val leftPred = pEl "SimplePredicate" [
                    attr ("field", fName), attr ("operator", "lessOrEqual"), attr ("value", thrStr)
                  ] []
                  val rightPred = pEl "SimplePredicate" [
                    attr ("field", fName), attr ("operator", "greaterThan"), attr ("value", thrStr)
                  ] []
                  val leftNode = buildNode (lc, leftPred, depth + 1)
                  val rightNode = buildNode (rc, rightPred, depth + 1)
                in
                  (predNode :: distNodes) @ [leftNode, rightNode]
                end
          in
            pEl "Node" [
              attr ("id", Int.toString u),
              attr ("score", scoreLbl),
              attr ("recordCount", fmtInt nSamp)
            ] children
          end
      val rootNode = buildNode (0, pEl "True" [] [], 0)
    in
      pEl "TreeModel"
        [attr ("functionName", "classification"),
         attr ("splitCharacteristic", "binarySplit"),
         attr ("missingValueStrategy", "none")]
        [buildMiningSchema (fNames, SOME tName), rootNode]
    end

  fun exportDecisionTree {featureNames, targetName} (model : MlTree.dt_classifier) : Xml.document =
    let
      val {classes, nFeatures, tree} = MlTree.dtClassifierTree model
      val (fNames, tName) = resolveFeatureAndTargetNames (nFeatures, featureNames, targetName)
      val dict = buildDataDictionaryClass (fNames, tName, classes)
      val treeNode = buildCartTreeModel (fNames, tName, classes, tree)
    in
      wrapPmml (dict, treeNode)
    end

  fun exportRandomForest {featureNames, targetName} (model : MlTree.rf_classifier) : Xml.document =
    let
      val {classes, nFeatures, trees} = MlTree.rfClassifierTrees model
      val (fNames, tName) = resolveFeatureAndTargetNames (nFeatures, featureNames, targetName)
      val dict = buildDataDictionaryClass (fNames, tName, classes)
      val segs =
        List.tabulate (Vector.length trees, fn i =>
          pEl "Segment" [attr ("id", Int.toString i)] [
            pEl "True" [] [],
            buildCartTreeModel (fNames, tName, classes, Vector.sub (trees, i))
          ])
      val modelNode =
        pEl "MiningModel"
          [attr ("functionName", "classification")]
          [buildMiningSchema (fNames, SOME tName),
           pEl "Segmentation" [attr ("multipleModelMethod", "average")] segs]
    in
      wrapPmml (dict, modelNode)
    end

  (* ---- 5. HistGbdtClassifier ---- *)

  fun buildGbdtTreeModel (fNames : string vector, tName : string, lr : real,
                          tree : MlGbdt.gbdt_tree) : Xml.node =
    let
      val maxDepth = #maxPmmlDepth MlError.defaultLimits
      val nodes = #nodes tree
      fun buildNode (u : int, predNode : Xml.node, depth : int) : Xml.node =
        if depth > maxDepth then
          MlError.fail (MlError.LimitExceeded, "PMML GBDT tree depth exceeds maxPmmlDepth")
        else
          let
            val nd = Vector.sub (nodes, u)
            val f = #feature nd
          in
            if f = ~1 then
              pEl "Node" [
                attr ("id", Int.toString u),
                attr ("score", fmtReal (lr * #value nd)),
                attr ("recordCount", fmtReal (#cover nd))
              ] [predNode]
            else
              let
                val lc = #leftChild nd
                val rc = #rightChild nd
                val fName = Vector.sub (fNames, f)
                val defChildId = Int.toString (if #defaultLeft nd then lc else rc)
                val (leftPred, rightPred) =
                  case #catLeft nd of
                    NONE =>
                      let val thrStr = fmtReal (#threshold nd)
                      in
                        (pEl "SimplePredicate" [
                           attr ("field", fName), attr ("operator", "lessOrEqual"), attr ("value", thrStr)
                         ] [],
                         pEl "SimplePredicate" [
                           attr ("field", fName), attr ("operator", "greaterThan"), attr ("value", thrStr)
                         ] [])
                      end
                  | SOME cats =>
                      let
                        val catStr = String.concatWith " " (List.map fmtInt cats)
                        val arrNode = pEl "Array" [
                          attr ("n", Int.toString (List.length cats)),
                          attr ("type", "int")
                        ] [XmlBuild.txt catStr]
                        val arrNode2 = pEl "Array" [
                          attr ("n", Int.toString (List.length cats)),
                          attr ("type", "int")
                        ] [XmlBuild.txt catStr]
                      in
                        (pEl "SimpleSetPredicate" [
                           attr ("field", fName), attr ("booleanOperator", "isIn")
                         ] [arrNode],
                         pEl "SimpleSetPredicate" [
                           attr ("field", fName), attr ("booleanOperator", "isNotIn")
                         ] [arrNode2])
                      end
              in
                pEl "Node" [
                  attr ("id", Int.toString u),
                  attr ("score", fmtReal (lr * #value nd)),
                  attr ("recordCount", fmtReal (#cover nd)),
                  attr ("defaultChild", defChildId)
                ] [predNode, buildNode (lc, leftPred, depth + 1), buildNode (rc, rightPred, depth + 1)]
              end
          end
      val rootNode = buildNode (0, pEl "True" [] [], 0)
    in
      pEl "TreeModel"
        [attr ("functionName", "regression"),
         attr ("splitCharacteristic", "binarySplit"),
         attr ("missingValueStrategy", "defaultChild")]
        [buildMiningSchema (fNames, NONE), rootNode]
    end

  fun exportGbdt {featureNames, targetName} (model : MlGbdt.classifier_model) : Xml.document =
    let
      val {classes, baseScores, trees, nFeatures, learningRate} = MlGbdt.classifierTrees model
      val k = Tensor.size classes
      val cv = Tensor.toVector classes
      val (fNames, tName) = resolveFeatureAndTargetNames (nFeatures, featureNames, targetName)
      val usedNames =
        Vector.foldl (fn (nm, s) => StringSet.add (s, nm)) (StringSet.singleton tName) fNames
      val dict = buildDataDictionaryClass (fNames, tName, classes)
      val nTrees = Vector.length trees
    in
      if k = 2 then
        let
          val b0 = Vector.sub (baseScores, 0)
          val sumSegs =
            List.tabulate (nTrees, fn i =>
              pEl "Segment" [attr ("id", Int.toString i)] [
                pEl "True" [] [],
                buildGbdtTreeModel (fNames, tName, learningRate, Vector.sub (trees, i))
              ])
          val marginField = freshFieldName ("gbdt_margin", usedNames)
          val sumModel =
            pEl "MiningModel"
              [attr ("functionName", "regression")]
              [buildMiningSchema (fNames, NONE),
               pEl "Output" [] [
                 pEl "OutputField" [attr ("name", marginField), attr ("optype", "continuous"),
                                    attr ("dataType", "double"), attr ("feature", "predictedValue")] []
               ],
               pEl "Segmentation" [attr ("multipleModelMethod", "sum")] sumSegs]
          val linkModel =
            pEl "RegressionModel"
              [attr ("functionName", "classification"),
               attr ("normalizationMethod", "logit"),
               attr ("targetFieldName", tName)]
              [pEl "MiningSchema" [] [
                 pEl "MiningField" [attr ("name", marginField), attr ("usageType", "active")] [],
                 pEl "MiningField" [attr ("name", tName), attr ("usageType", "target")] []
               ],
               pEl "RegressionTable" [attr ("intercept", fmtReal b0), attr ("targetCategory", fmtInt64 (Vector.sub (cv, 1)))] [
                 pEl "NumericPredictor" [attr ("name", marginField), attr ("exponent", "1"), attr ("coefficient", "1")] []
               ],
               pEl "RegressionTable" [attr ("intercept", "0"), attr ("targetCategory", fmtInt64 (Vector.sub (cv, 0)))] []]
          val chainModel =
            pEl "MiningModel"
              [attr ("functionName", "classification")]
              [buildMiningSchema (fNames, SOME tName),
               pEl "Segmentation" [attr ("multipleModelMethod", "modelChain")] [
                 pEl "Segment" [attr ("id", "ensemble")] [pEl "True" [] [], sumModel],
                 pEl "Segment" [attr ("id", "link")] [pEl "True" [] [], linkModel]
               ]]
        in
          wrapPmml (dict, chainModel)
        end
      else
        let
          val nRounds = nTrees div k
          val marginFields =
            let
              val usedRef = ref usedNames
            in
              Vector.tabulate (k, fn c =>
                let
                  val mf = freshFieldName ("gbdt_margin_" ^ Int.toString c, !usedRef)
                in
                  usedRef := StringSet.add (!usedRef, mf);
                  mf
                end)
            end
          fun classSumSegment (c : int) : Xml.node =
            let
              val mField = Vector.sub (marginFields, c)
              val cSegs =
                List.tabulate (nRounds, fn r =>
                  let val tIdx = r * k + c
                  in
                    pEl "Segment" [attr ("id", Int.toString tIdx)] [
                      pEl "True" [] [],
                      buildGbdtTreeModel (fNames, tName, learningRate, Vector.sub (trees, tIdx))
                    ]
                  end)
            in
              pEl "Segment" [attr ("id", "class_" ^ Int.toString c)] [
                pEl "True" [] [],
                pEl "MiningModel"
                  [attr ("functionName", "regression")]
                  [buildMiningSchema (fNames, NONE),
                   pEl "Output" [] [
                     pEl "OutputField" [attr ("name", mField), attr ("optype", "continuous"),
                                        attr ("dataType", "double"), attr ("feature", "predictedValue")] []
                   ],
                   pEl "Segmentation" [attr ("multipleModelMethod", "sum")] cSegs]
              ]
            end
          val regTables =
            List.tabulate (k, fn c =>
              let
                val mField = Vector.sub (marginFields, c)
                val bc = Vector.sub (baseScores, c)
              in
                pEl "RegressionTable"
                  [attr ("intercept", fmtReal bc), attr ("targetCategory", fmtInt64 (Vector.sub (cv, c)))]
                  [pEl "NumericPredictor" [attr ("name", mField), attr ("exponent", "1"), attr ("coefficient", "1")] []]
              end)
          val linkSeg =
            pEl "Segment" [attr ("id", "softmax")] [
              pEl "True" [] [],
              pEl "RegressionModel"
                [attr ("functionName", "classification"),
                 attr ("normalizationMethod", "softmax"),
                 attr ("targetFieldName", tName)]
                (pEl "MiningSchema" []
                   (List.tabulate (k, fn c =>
                      pEl "MiningField" [attr ("name", Vector.sub (marginFields, c)), attr ("usageType", "active")] [])
                    @ [pEl "MiningField" [attr ("name", tName), attr ("usageType", "target")] []])
                 :: regTables)
            ]
          val segs = List.tabulate (k, classSumSegment) @ [linkSeg]
          val chainModel =
            pEl "MiningModel"
              [attr ("functionName", "classification")]
              [buildMiningSchema (fNames, SOME tName),
               pEl "Segmentation" [attr ("multipleModelMethod", "modelChain")] segs]
        in
          wrapPmml (dict, chainModel)
        end
    end

  (* ---- 6. SupportVectorMachineModel ---- *)

  fun exportSvc {featureNames, targetName} (model : MlSvm.svc_model) : Xml.document =
    let
      val {supportVectors, dualCoef, intercept, classes, nSupport, kernel, ...} =
        MlSvm.svcSupportVectors model
      val (totalSV, p) =
        case Tensor.shape supportVectors of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "invalid supportVectors shape")
      val (fNames, tName) = resolveFeatureAndTargetNames (p, featureNames, targetName)
      val dict = buildDataDictionaryClass (fNames, tName, classes)

      val kernelNode =
        case kernel of
          MlSvm.LinearKernel => pEl "LinearKernelType" [] []
        | MlSvm.RbfKernel gOpt =>
            pEl "RadialBasisKernelType" [attr ("gamma", fmtReal (Option.getOpt (gOpt, 1.0)))] []
        | MlSvm.PolyKernel {degree, gamma, coef0} =>
            pEl "PolynomialKernelType" [
              attr ("gamma", fmtReal (Option.getOpt (gamma, 1.0))),
              attr ("coef0", fmtReal coef0),
              attr ("degree", fmtReal (Real.fromInt degree))
            ] []
        | MlSvm.SigmoidKernel {gamma, coef0} =>
            pEl "SigmoidKernelType" [
              attr ("gamma", fmtReal (Option.getOpt (gamma, 1.0))),
              attr ("coef0", fmtReal coef0)
            ] []
        | MlSvm.PrecomputedKernel =>
            MlError.fail (MlError.UnsupportedOperation, "PMML SupportVectorMachineModel does not support PrecomputedKernel")

      val svRv = Tensor.toRealVector (Tensor.contiguous supportVectors)
      val dcRv = Tensor.toRealVector (Tensor.contiguous dualCoef)
      val intRv = Tensor.toRealVector (Tensor.contiguous intercept)
      val cv = Tensor.toVector classes
      val k = Vector.length cv
      val nsV = Vector.map Int64.toInt (Tensor.toVector nSupport)

      val vecFields =
        pEl "VectorFields" [attr ("numberOfFields", Int.toString p)]
          (List.tabulate (p, fn j => pEl "FieldRef" [attr ("field", Vector.sub (fNames, j))] []))
      val vecInsts =
        List.tabulate (totalSV, fn s =>
          let
            val base = s * p
            val valsStr = String.concatWith " " (List.tabulate (p, fn j => fmtReal (RealVector.sub (svRv, base + j))))
          in
            pEl "VectorInstance" [attr ("id", Int.toString s)] [
              pEl "REAL-Array" [attr ("n", Int.toString p)] [XmlBuild.txt valsStr]
            ]
          end)
      val vecDict =
        pEl "VectorDictionary" [attr ("numberOfVectors", Int.toString totalSV)] (vecFields :: vecInsts)

      val svStartArr = Array.array (k, 0)
      val () =
        let
          fun lp (c, acc) = if c >= k then () else (Array.update (svStartArr, c, acc); lp (c + 1, acc + Vector.sub (nsV, c)))
        in lp (0, 0) end

      val svmMachinesRev = ref ([] : Xml.node list)
      val piRef = ref 0
      val () =
        let
          fun lpI i =
            if i >= k then ()
            else
              let
                val sI = Array.sub (svStartArr, i)
                val cI = Vector.sub (nsV, i)
                fun lpJ j =
                  if j >= k then ()
                  else
                    let
                      val sJ = Array.sub (svStartArr, j)
                      val cJ = Vector.sub (nsV, j)
                      val pi = !piRef
                      val () = piRef := pi + 1
                      val bVal = RealVector.sub (intRv, pi)
                      val (catA, catB) =
                        if k = 2 then (Vector.sub (cv, 1), Vector.sub (cv, 0))
                        else (Vector.sub (cv, i), Vector.sub (cv, j))
                      val rowI = if k = 2 then 0 else j - 1
                      val rowJ = if k = 2 then 0 else i
                      val svEntries =
                        List.tabulate (cI, fn u => (sI + u, RealVector.sub (dcRv, rowI * totalSV + sI + u)))
                        @ List.tabulate (cJ, fn u => (sJ + u, RealVector.sub (dcRv, rowJ * totalSV + sJ + u)))
                      val svNodes = List.map (fn (id, _) => pEl "SupportVector" [attr ("vectorId", Int.toString id)] []) svEntries
                      val coefNodes = List.map (fn (_, w) => pEl "Coefficient" [attr ("value", fmtReal w)] []) svEntries
                      val mach =
                        pEl "SupportVectorMachine" [
                          attr ("targetCategory", fmtInt64 catA),
                          attr ("alternateTargetCategory", fmtInt64 catB)
                        ] [
                          pEl "SupportVectors" [attr ("numberOfSupportVectors", Int.toString (List.length svEntries)),
                                                attr ("numberOfAttributes", Int.toString p)] svNodes,
                          pEl "Coefficients" [attr ("absoluteValue", fmtReal bVal),
                                              attr ("numberOfCoefficients", Int.toString (List.length coefNodes))] coefNodes
                        ]
                    in
                      svmMachinesRev := mach :: !svmMachinesRev;
                      lpJ (j + 1)
                    end
              in
                lpJ (i + 1);
                lpI (i + 1)
              end
        in lpI 0 end

      val modelNode =
        pEl "SupportVectorMachineModel" [
          attr ("functionName", "classification"),
          attr ("svmRepresentation", "SupportVectors"),
          attr ("classificationMethod", "OneAgainstOne")
        ] ([buildMiningSchema (fNames, SOME tName), kernelNode, vecDict] @ List.rev (!svmMachinesRev))
    in
      wrapPmml (dict, modelNode)
    end

  (* ---- 7. ClusteringModel (KMeans) ---- *)

  fun exportKMeans {featureNames} (model : MlCluster.kmeans_model) : Xml.document =
    let
      val {centers, labels, ...} = MlCluster.kmeansInfo model
      val (k, p) =
        case Tensor.shape centers of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "invalid KMeans centers shape")
      val fNames = resolveFeatureNames (p, featureNames)
      val dict = buildDataDictionaryCluster fNames
      val cRv = Tensor.toRealVector (Tensor.contiguous centers)
      val counts = Array.array (k, 0)
      val () =
        Vector.app (fn l64 =>
          let val c = Int64.toInt l64 handle Overflow => ~1
          in if c >= 0 andalso c < k then Array.update (counts, c, Array.sub (counts, c) + 1) else () end)
          (Tensor.toVector labels)
      val compMeasure =
        pEl "ComparisonMeasure" [attr ("kind", "distance")] [pEl "squaredEuclidean" [] []]
      val cFields =
        List.tabulate (p, fn j =>
          pEl "ClusteringField" [attr ("field", Vector.sub (fNames, j)), attr ("compareFunction", "absDiff")] [])
      val clusters =
        List.tabulate (k, fn c =>
          let
            val base = c * p
            val valsStr = String.concatWith " " (List.tabulate (p, fn j => fmtReal (RealVector.sub (cRv, base + j))))
          in
            pEl "Cluster" [
              attr ("id", Int.toString c),
              attr ("name", "cluster_" ^ Int.toString c),
              attr ("size", Int.toString (Array.sub (counts, c)))
            ] [
              pEl "Array" [attr ("n", Int.toString p), attr ("type", "real")] [XmlBuild.txt valsStr]
            ]
          end)
      val modelNode =
        pEl "ClusteringModel" [
          attr ("functionName", "clustering"),
          attr ("modelClass", "centerBased"),
          attr ("numberOfClusters", Int.toString k)
        ] ([buildMiningSchema (fNames, NONE), compMeasure] @ cFields @ clusters)
    in
      wrapPmml (dict, modelNode)
    end

  (* ---- 8. NaiveBayesModel ---- *)

  fun exportNaiveBayes {featureNames, targetName} (model : MlLinear.nb_model) : Xml.document =
    let
      val {kind, classes, logPriors, featureStats, extra} = MlLinear.nbInfo model
      val (k, p) =
        case Tensor.shape featureStats of
          [r, c] => (r, c)
        | _ => MlError.fail (MlError.ShapeMismatch, "invalid NB featureStats shape")
      val (fNames, tName) = resolveFeatureAndTargetNames (p, featureNames, targetName)
      val dict = buildDataDictionaryClass (fNames, tName, classes)
      val cv = Tensor.toVector classes
      val lpRv = Tensor.toRealVector (Tensor.contiguous logPriors)
      val fsRv = Tensor.toRealVector (Tensor.contiguous featureStats)

      val inputsNode =
        if kind = "gaussian" then
          let
            val varRv =
              case extra of
                SOME ex => Tensor.toRealVector (Tensor.contiguous ex)
              | NONE => MlError.fail (MlError.InvalidFormat, "GaussianNb missing variance tensor")
            val bInputs =
              List.tabulate (p, fn j =>
                let
                  val stats =
                    List.tabulate (k, fn c =>
                      let
                        val mu = RealVector.sub (fsRv, c * p + j)
                        val v = RealVector.sub (varRv, c * p + j)
                      in
                        pEl "TargetValueStat" [attr ("value", fmtInt64 (Vector.sub (cv, c)))] [
                          pEl "GaussianDistribution" [attr ("mean", fmtReal mu), attr ("variance", fmtReal v)] []
                        ]
                      end)
                in
                  pEl "BayesInput" [attr ("fieldName", Vector.sub (fNames, j))] [
                    pEl "TargetValueStats" [] stats
                  ]
                end)
          in
            pEl "BayesInputs" [] bInputs
          end
        else
          let
            val bInputs =
              List.tabulate (p, fn j =>
                let
                  val tCounts =
                    List.tabulate (k, fn c =>
                      let val prob = Math.exp (RealVector.sub (fsRv, c * p + j))
                      in
                        pEl "TargetValueCount" [
                          attr ("value", fmtInt64 (Vector.sub (cv, c))),
                          attr ("count", fmtReal prob)
                        ] []
                      end)
                in
                  pEl "BayesInput" [attr ("fieldName", Vector.sub (fNames, j))] [
                    pEl "PairCounts" [attr ("value", "1")] [
                      pEl "TargetValueCounts" [] tCounts
                    ]
                  ]
                end)
          in
            pEl "BayesInputs" [] bInputs
          end

      val outputNode =
        pEl "BayesOutput" [attr ("fieldName", tName)] [
          pEl "TargetValueCounts" []
            (List.tabulate (k, fn c =>
               pEl "TargetValueCount" [
                 attr ("value", fmtInt64 (Vector.sub (cv, c))),
                 attr ("count", fmtReal (Math.exp (RealVector.sub (lpRv, c))))
               ] []))
        ]

      val modelNode =
        pEl "NaiveBayesModel" [
          attr ("functionName", "classification"),
          attr ("threshold", "0.001")
        ] [buildMiningSchema (fNames, SOME tName), inputsNode, outputNode]
    in
      wrapPmml (dict, modelNode)
    end

  fun toString (doc : Xml.document) : string =
    Xml.write pmmlWriteConfig doc

  fun writeFile (path : string, doc : Xml.document) : unit =
    Xml.writeFile pmmlWriteConfig path doc
end
