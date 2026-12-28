(* Pretty-printing documents and publication tables (`ASCII`, `Markdown`, `LaTeX`,
   and `HTML`) for hypothesis tests, regression, GLMs, GAMs, mixed models,
   econometrics, survival, time series, and Bayesian MCMC diagnostics.

   Implements: STATS_PRETTY *)
structure StatsPretty :> STATS_PRETTY =
struct
  type print_options = {
    precision : int,
    maxWidth : int,
    showStars : bool,
    showCi : bool
  }

  datatype table_format =
      FormatAscii
    | FormatMarkdown
    | FormatLatex
    | FormatHtml

  datatype stargazer_model =
      StargazerOls of Regression.ols_fit
    | StargazerGlm of Glm.glm_fit
    | StargazerGam of Gam.gam_fit
    | StargazerLmer of MixedEffects.lmer_fit
    | StargazerIv of Econometrics.iv_fit
    | StargazerPanel of Econometrics.panel_fit
    | StargazerCox of Survival.cox_fit

  val defaultOptions : print_options = {
    precision = 4,
    maxWidth = 100,
    showStars = true,
    showCi = true
  }

  (* ---- Formatting Primitives ---- *)

  fun clampPrec (opts : print_options) : int =
    Int.max (0, Int.min (12, #precision opts))

  fun clampWidth (opts : print_options) : int =
    Int.max (20, Int.min (10000, #maxWidth opts))

  fun fixTilde (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun sanitizeText (s : string) : string =
    String.translate (fn c =>
      let val k = Char.ord c
      in
        if k = 9 orelse k = 10 orelse k = 13 then " "
        else if k < 32 orelse k = 127 then ""
        else String.str c
      end) s

  fun fmtInt (n : int) : string =
    fixTilde (Int.toString n)

  fun fmtInt64 (n : Int64.int) : string =
    fixTilde (Int64.toString n)

  fun fmtBool (b : bool) : string =
    if b then "true" else "false"

  fun fmtReal (opts : print_options) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = clampPrec opts
        val ax = Real.abs x
        val eff = if ax < 0.5e~14 then 0.0 else x
        val raw =
          if Real.== (eff, 0.0) then
            if p = 0 then "0" else "0." ^ CharVector.tabulate (p, fn _ => #"0")
          else if ax >= 1.0e7 orelse (ax > 0.0 andalso ax < 1.0e~4) then
            Real.fmt (StringCvt.SCI (SOME p)) eff
          else
            Real.fmt (StringCvt.FIX (SOME p)) eff
      in
        fixTilde raw
      end

  fun fmtPVal (opts : print_options) (p : real) : string =
    if Real.isNan p then "nan"
    else if not (Real.isFinite p) then
      if p < 0.0 then "-inf" else "inf"
    else if p >= 0.0 andalso p < 1.0e~4 then
      if p <= 0.0 then "<0.0001"
      else fixTilde (Real.fmt (StringCvt.SCI (SOME 2)) p)
    else
      fmtReal opts p

  fun sigStars (p : real) : string =
    if not (Real.isFinite p) then ""
    else if p < 0.001 then "***"
    else if p < 0.01 then "**"
    else if p < 0.05 then "*"
    else ""

  fun sigLegend (opts : print_options) : string =
    if #showStars opts then "Signif. codes: *** p < 0.001, ** p < 0.01, * p < 0.05"
    else ""

  fun dispWidth (s : string) : int =
    let
      val n = String.size s
      fun lp (i, cols) =
        if i >= n then cols
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b >= 128 andalso b < 192 then lp (i + 1, cols)
            else lp (i + 1, cols + 1)
          end
    in
      lp (0, 0)
    end

  fun repeatStr (n : int, s : string) : string =
    if n <= 0 then ""
    else String.concat (List.tabulate (n, fn _ => s))

  fun padLeft (w : int, s : string) : string =
    let val k = w - dispWidth s
    in if k <= 0 then s else CharVector.tabulate (k, fn _ => #" ") ^ s end

  fun padRight (w : int, s : string) : string =
    let val k = w - dispWidth s
    in if k <= 0 then s else s ^ CharVector.tabulate (k, fn _ => #" ") end

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  datatype align_dir = AlignLeft | AlignRight

  fun makeTableDoc (aligns : align_dir list)
                   (headers : string list)
                   (rows : string list list) : unit Pretty.doc =
    let
      val cleanHeaders = List.map sanitizeText headers
      val cleanRows = List.map (List.map sanitizeText) rows
      val nCols = List.length cleanHeaders
      val widthsArr = Array.array (nCols, 0)
      fun updWidths (cells : string list) : unit =
        let
          fun lp (_, []) = ()
            | lp (c, s :: ss) =
                (if c < nCols then
                   let val w = dispWidth s
                   in if w > Array.sub (widthsArr, c) then Array.update (widthsArr, c, w) else () end
                 else ();
                 lp (c + 1, ss))
        in
          lp (0, cells)
        end
      val () = updWidths cleanHeaders
      val () = List.app updWidths cleanRows
      val widths = List.tabulate (nCols, fn c => Array.sub (widthsArr, c))

      fun ruleLine () : unit Pretty.doc =
        let
          val segs = List.map (fn w => repeatStr (w + 2, "-")) widths
        in
          Pretty.text ("+" ^ String.concatWith "+" segs ^ "+")
        end

      fun rowLine (useAlign : bool) (cells : string list) : unit Pretty.doc =
        let
          fun fmtCells (_, _, []) = []
            | fmtCells (w :: ws, a :: als, s :: ss) =
                let
                  val padded =
                    if not useAlign then padRight (w, s)
                    else
                      case a of
                        AlignLeft => padRight (w, s)
                      | AlignRight => padLeft (w, s)
                in
                  (" " ^ padded ^ " ") :: fmtCells (ws, als, ss)
                end
            | fmtCells _ = []
        in
          Pretty.text ("|" ^ String.concatWith "|" (fmtCells (widths, aligns, cells)) ^ "|")
        end

      val rule = ruleLine ()
      val hdrLine = rowLine false cleanHeaders
      val bodyLines = List.map (rowLine true) cleanRows
    in
      joinLines ([rule, hdrLine, rule] @ bodyLines @ [rule])
    end

  fun coefTableDoc (opts : print_options)
                   (statName : string)
                   (rows : Regression.coef_row vector) : unit Pretty.doc =
    if Vector.length rows = 0 then Pretty.text "(no coefficients)"
    else
      let
        val showCi = #showCi opts
        val showStars = #showStars opts
        val headers =
          ["Term", "Estimate", "Std. Error", statName, "p-value"]
          @ (if showCi then ["95% CI"] else [])
          @ (if showStars then [""] else [])
        val aligns =
          [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
          @ (if showCi then [AlignRight] else [])
          @ (if showStars then [AlignLeft] else [])
        val body =
          List.tabulate (Vector.length rows, fn i =>
            let val r = Vector.sub (rows, i)
            in
              if #aliased r then
                ["# " ^ #name r, "(aliased)", "NA", "NA", "NA"]
                @ (if showCi then ["NA"] else [])
                @ (if showStars then [""] else [])
              else
                let
                  val ciStr = "[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"
                  val starStr = sigStars (#pValue r)
                in
                  [#name r,
                   fmtReal opts (#estimate r),
                   fmtReal opts (#se r),
                   fmtReal opts (#stat r),
                   fmtPVal opts (#pValue r)]
                  @ (if showCi then [ciStr] else [])
                  @ (if showStars then [starStr] else [])
                end
            end)
        val tbl = makeTableDoc aligns headers body
      in
        if showStars then joinLines [tbl, Pretty.text (sigLegend opts)]
        else tbl
      end

  fun matrixDoc (opts : print_options)
                (title : string)
                (rowLabels : string list)
                (colLabels : string list)
                (mat : Tensor.f64) : unit Pretty.doc =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous mat)
      val (nr, nc) =
        case Tensor.shape mat of
          [r, c] => (r, c)
        | _ => (0, 0)
    in
      if nr = 0 orelse nc = 0 then Pretty.text (title ^ ": <empty>")
      else
        let
          val headers = "" :: colLabels
          val aligns = AlignLeft :: List.tabulate (nc, fn _ => AlignRight)
          val rows =
            List.tabulate (nr, fn i =>
              let val rName = List.nth (rowLabels, i) handle Subscript => "r" ^ fmtInt i
              in
                rName :: List.tabulate (nc, fn j => fmtReal opts (RealVector.sub (rv, i * nc + j)))
              end)
        in
          joinLines [Pretty.text title, makeTableDoc aligns headers rows]
        end
    end

  (* ---- 1. Hypothesis Test ---- *)

  fun docTest (opts : print_options) (res : HypothesisTest.test_result) : unit Pretty.doc =
    let
      val altStr =
        case #alternative res of
          HypothesisTest.TwoSided => "two-sided"
        | HypothesisTest.Less => "less"
        | HypothesisTest.Greater => "greater"
      val dfStr =
        case #df res of
          NONE => ""
        | SOME d => ", df = " ^ fmtReal opts d
      val stars = if #showStars opts then " " ^ sigStars (#pValue res) else ""
      val line1 = Pretty.text (sanitizeText (#method res))
      val line2 =
        Pretty.text (
          "statistic = " ^ fmtReal opts (#statistic res)
          ^ dfStr
          ^ ", p-value = " ^ fmtPVal opts (#pValue res) ^ stars)
      val estPart =
        case #estimate res of
          NONE => ""
        | SOME e => "estimate = " ^ fmtReal opts e ^ ", "
      val line3 =
        Pretty.text (
          estPart
          ^ "null = " ^ fmtReal opts (#nullValue res)
          ^ ", alternative = " ^ altStr)
      val ciLines =
        if not (#showCi opts) then []
        else
          case #ci res of
            NONE => []
          | SOME (lo, hi) =>
              [Pretty.text ("confidence interval: [" ^ fmtReal opts lo ^ ", " ^ fmtReal opts hi ^ "]")]
    in
      joinLines ([line1, line2, line3] @ ciLines)
    end

  (* ---- 2. Regression Models ---- *)

  fun docOls (opts : print_options) (fit : Regression.ols_fit) : unit Pretty.doc =
    let
      val s = Regression.summary fit
      val rows = Regression.coefTable fit
      val hdr =
        Pretty.text (
          "OLS Linear Regression (n=" ^ fmtInt (#n s)
          ^ ", rank=" ^ fmtInt (#rank s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s) ^ ")")
      val stats1 =
        Pretty.text (
          "R2=" ^ fmtReal opts (#rSquared s)
          ^ " | Adj.R2=" ^ fmtReal opts (#adjRSquared s)
          ^ " | F(" ^ fmtInt (#dfModel s) ^ ", " ^ fmtInt (#dfResid s) ^ ")="
          ^ fmtReal opts (#fStat s) ^ " (p=" ^ fmtPVal opts (#fPValue s) ^ ")")
      val stats2 =
        Pretty.text (
          "Sigma=" ^ fmtReal opts (#sigma s)
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, stats1, stats2, coefTableDoc opts "t" rows]
    end

  fun docRobust (opts : print_options) (fit : Regression.robust_fit) : unit Pretty.doc =
    let
      val rows = Regression.robustCoefTable fit
      val hdr = Pretty.text ("Robust Regression (p=" ^ fmtInt (Vector.length rows) ^ ")")
    in
      joinLines [hdr, coefTableDoc opts "t" rows]
    end

  fun docQuantile (opts : print_options) (fit : Regression.quantile_fit) : unit Pretty.doc =
    let
      val rows = Regression.quantileCoefTable fit
      val gap = Regression.quantileDualityGap fit
      val hdr =
        Pretty.text (
          "Quantile Regression (p=" ^ fmtInt (Vector.length rows)
          ^ ", duality_gap=" ^ fmtReal opts gap ^ ")")
    in
      joinLines [hdr, coefTableDoc opts "t" rows]
    end

  (* ---- 3. Generalized Linear & Discrete-Choice Models ---- *)

  fun docGlm (opts : print_options) (fit : Glm.glm_fit) : unit Pretty.doc =
    let
      val s = Glm.summary fit
      val rows = Glm.coefTable fit
      val thetaPart =
        case #theta s of
          NONE => ""
        | SOME th => " | theta=" ^ fmtReal opts th
      val hdr =
        Pretty.text (
          "Generalized Linear Model (n=" ^ fmtInt (#n s)
          ^ ", df_null=" ^ fmtInt (#dfNull s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats1 =
        Pretty.text (
          "Deviance=" ^ fmtReal opts (#deviance s)
          ^ " | Null Dev=" ^ fmtReal opts (#nullDeviance s)
          ^ " | Dispersion=" ^ fmtReal opts (#dispersion s)
          ^ thetaPart)
      val stats2 =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s)
          ^ " | McFadden R2=" ^ fmtReal opts (#pseudoR2McFadden s))
    in
      joinLines [hdr, stats1, stats2, coefTableDoc opts "z" rows]
    end

  fun docMnlogit (opts : print_options) (fit : Glm.mnlogit_fit) : unit Pretty.doc =
    let
      val s = Glm.mnlogitSummary fit
      val rows = Glm.mnlogitCoefTable fit
      val hdr =
        Pretty.text (
          "Multinomial Logit (n=" ^ fmtInt (#n s)
          ^ ", classes=" ^ fmtInt (#nClasses s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | Null LogLik=" ^ fmtReal opts (#nullLogLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s)
          ^ " | McFadden R2=" ^ fmtReal opts (#pseudoR2McFadden s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun docOrdinal (opts : print_options) (fit : Glm.ordinal_fit) : unit Pretty.doc =
    let
      val s = Glm.ordinalSummary fit
      val rows = Glm.ordinalCoefTable fit
      val hdr =
        Pretty.text (
          "Ordinal Regression (n=" ^ fmtInt (#n s)
          ^ ", classes=" ^ fmtInt (#nClasses s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | Null LogLik=" ^ fmtReal opts (#nullLogLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun docTobit (opts : print_options) (fit : Glm.tobit_fit) : unit Pretty.doc =
    let
      val s = Glm.tobitSummary fit
      val rows = Glm.tobitCoefTable fit
      val hdr =
        Pretty.text (
          "Tobit Censored Regression (n=" ^ fmtInt (#n s)
          ^ ", left=" ^ fmtInt (#nLeftCensored s)
          ^ ", uncensored=" ^ fmtInt (#nUncensored s)
          ^ ", right=" ^ fmtInt (#nRightCensored s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "Sigma=" ^ fmtReal opts (#sigma s)
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun docHeckman (opts : print_options) (fit : Glm.heckman_fit) : unit Pretty.doc =
    let
      val s = Glm.heckmanSummary fit
      val rows = Glm.heckmanCoefTable fit
      val llStr =
        case #logLik s of
          NONE => ""
        | SOME ll => " | LogLik=" ^ fmtReal opts ll
      val hdr =
        Pretty.text (
          "Heckman Selection Model (n=" ^ fmtInt (#n s)
          ^ ", selected=" ^ fmtInt (#nSelected s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "Sigma=" ^ fmtReal opts (#sigma s)
          ^ " | rho=" ^ fmtReal opts (#rho s)
          ^ " | IMR=" ^ fmtReal opts (#lambdaImr s)
          ^ " (SE=" ^ fmtReal opts (#lambdaSe s) ^ ", p=" ^ fmtPVal opts (#lambdaPValue s) ^ ")"
          ^ llStr)
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  (* ---- 4. Generalized Additive Models ---- *)

  fun docGam (opts : print_options) (fit : Gam.gam_fit) : unit Pretty.doc =
    let
      val s = Gam.summary fit
      val crows = Gam.coefTable fit
      val srows = Gam.smoothTable fit
      val hdr =
        Pretty.text (
          "Generalized Additive Model (n=" ^ fmtInt (#n s)
          ^ ", edf=" ^ fmtReal opts (#edf s)
          ^ ", df_resid=" ^ fmtReal opts (#dfResid s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats1 =
        Pretty.text (
          "Dev.Explained=" ^ fmtReal opts (#devianceExplained s * 100.0) ^ "%"
          ^ " | Scale=" ^ fmtReal opts (#scale s)
          ^ " | GCV=" ^ fmtReal opts (#gcv s)
          ^ " | REML=" ^ fmtReal opts (#reml s))
      val stats2 =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
      val showStars = #showStars opts
      val smoothDoc =
        if Vector.length srows = 0 then Pretty.empty
        else
          let
            val sHeaders =
              ["Smooth", "edf", "Ref.df", "Stat", "p-value", "Lambda"]
              @ (if showStars then [""] else [])
            val sAligns =
              [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight, AlignRight]
              @ (if showStars then [AlignLeft] else [])
            val sBody =
              List.tabulate (Vector.length srows, fn i =>
                let
                  val r = Vector.sub (srows, i)
                  val lamVec = #lambda r
                  val lamStr =
                    String.concatWith ","
                      (List.tabulate (Vector.length lamVec, fn j => fmtReal opts (Vector.sub (lamVec, j))))
                in
                  [#name r,
                   fmtReal opts (#edf r),
                   fmtReal opts (#refDf r),
                   fmtReal opts (#stat r),
                   fmtPVal opts (#pValue r),
                   lamStr]
                  @ (if showStars then [sigStars (#pValue r)] else [])
                end)
          in
            joinLines [Pretty.text "Smooth terms:", makeTableDoc sAligns sHeaders sBody]
          end
      val parts =
        [hdr, stats1, stats2]
        @ (if Vector.length crows > 0 then [Pretty.text "Parametric terms:", coefTableDoc opts "t" crows] else [])
        @ (if Vector.length srows > 0 then [smoothDoc] else [])
    in
      joinLines parts
    end

  (* ---- 5. Mixed-Effects & GEE ---- *)

  fun varCompDoc (opts : print_options) (vc : MixedEffects.var_comp_row vector) : unit Pretty.doc =
    if Vector.length vc = 0 then Pretty.empty
    else
      let
        val rows =
          List.concat (List.tabulate (Vector.length vc, fn i =>
            let
              val blk = Vector.sub (vc, i)
              val cols = #colNames blk
              val covRv = Tensor.toRealVector (Tensor.contiguous (#cov blk))
              val sdRv = Tensor.toRealVector (Tensor.contiguous (#sd blk))
              val q = Vector.length cols
              val covMatDim =
                case Tensor.shape (#cov blk) of
                  [r, _] => r
                | _ => q
            in
              List.tabulate (q, fn j =>
                let
                  val varVal =
                    if j * covMatDim + j < RealVector.length covRv then
                      RealVector.sub (covRv, j * covMatDim + j)
                    else
                      let val s = RealVector.sub (sdRv, j) in s * s end
                  val sdVal =
                    if j < RealVector.length sdRv then RealVector.sub (sdRv, j)
                    else Math.sqrt (Real.max (0.0, varVal))
                in
                  [if j = 0 then #termName blk else "",
                   Vector.sub (cols, j),
                   fmtReal opts varVal,
                   fmtReal opts sdVal]
                end)
            end))
      in
        joinLines [
          Pretty.text "Random effects:",
          makeTableDoc [AlignLeft, AlignLeft, AlignRight, AlignRight]
            ["Group", "Name", "Variance", "Std.Dev"] rows
        ]
      end

  fun fixedEffectTableDoc (opts : print_options)
                          (rows : MixedEffects.fixed_effect_row vector) : unit Pretty.doc =
    if Vector.length rows = 0 then Pretty.text "(no fixed effects)"
    else
      let
        val showCi = #showCi opts
        val showStars = #showStars opts
        val hasDf =
          Vector.foldl (fn (r, acc) => acc orelse Option.isSome (#df r)) false rows
        val headers =
          ["Term", "Estimate", "Std. Error"]
          @ (if hasDf then ["df"] else [])
          @ ["Stat", "p-value"]
          @ (if showCi then ["95% CI"] else [])
          @ (if showStars then [""] else [])
        val aligns =
          [AlignLeft, AlignRight, AlignRight]
          @ (if hasDf then [AlignRight] else [])
          @ [AlignRight, AlignRight]
          @ (if showCi then [AlignRight] else [])
          @ (if showStars then [AlignLeft] else [])
        val body =
          List.tabulate (Vector.length rows, fn i =>
            let
              val r = Vector.sub (rows, i)
              val dfCell =
                if not hasDf then []
                else [case #df r of NONE => "" | SOME d => fmtReal opts d]
              val ciCell =
                if showCi then ["[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"]
                else []
              val starCell = if showStars then [sigStars (#pValue r)] else []
            in
              [#name r, fmtReal opts (#estimate r), fmtReal opts (#se r)]
              @ dfCell
              @ [fmtReal opts (#stat r), fmtPVal opts (#pValue r)]
              @ ciCell
              @ starCell
            end)
        val tbl = makeTableDoc aligns headers body
      in
        if showStars then joinLines [tbl, Pretty.text (sigLegend opts)]
        else tbl
      end

  fun docLmer (opts : print_options) (fit : MixedEffects.lmer_fit) : unit Pretty.doc =
    let
      val s = MixedEffects.summaryLmer fit
      val fe = MixedEffects.fixedEffects MixedEffects.DfAsymptotic fit
      val vc = MixedEffects.varianceComponents fit
      val iccRes = MixedEffects.icc fit
      val modeStr = if #reml s then "REML" else "ML"
      val hdr =
        Pretty.text (
          "Linear Mixed Model [" ^ modeStr ^ "] (n=" ^ fmtInt (#n s)
          ^ ", p=" ^ fmtInt (#p s)
          ^ ", q=" ^ fmtInt (#q s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | Deviance=" ^ fmtReal opts (#deviance s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s)
          ^ " | Sigma=" ^ fmtReal opts (#sigma s))
      val iccLine =
        Pretty.text (
          "ICC(adjusted)=" ^ fmtReal opts (#adjusted iccRes)
          ^ " | ICC(unadjusted)=" ^ fmtReal opts (#unadjusted iccRes))
    in
      joinLines [hdr, stats, iccLine, varCompDoc opts vc, Pretty.text "Fixed effects:", fixedEffectTableDoc opts fe]
    end

  fun docGlmer (opts : print_options) (fit : MixedEffects.glmer_fit) : unit Pretty.doc =
    let
      val s = MixedEffects.glmerSummary fit
      val fe = MixedEffects.glmerFixedEffects fit
      val vc = MixedEffects.glmerVarianceComponents fit
      val hdr =
        Pretty.text (
          "Generalized Linear Mixed Model (n=" ^ fmtInt (#n s)
          ^ ", nAgq=" ^ fmtInt (#nAgq s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "Dispersion=" ^ fmtReal opts (#dispersion s)
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | Deviance=" ^ fmtReal opts (#deviance s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, stats, varCompDoc opts vc, Pretty.text "Fixed effects:", fixedEffectTableDoc opts fe]
    end

  fun docGee (opts : print_options) (fit : MixedEffects.gee_fit) : unit Pretty.doc =
    let
      val s = MixedEffects.geeSummary fit
      val rows = MixedEffects.geeCoefTable fit
      val alphaStr =
        case #alphaCorr s of
          NONE => ""
        | SOME a => " | alpha=" ^ fmtReal opts a
      val hdr =
        Pretty.text (
          "Generalized Estimating Equations (n=" ^ fmtInt (#n s)
          ^ ", clusters=" ^ fmtInt (#nClusters s)
          ^ ", clusterSize=[" ^ fmtInt (#minClusterSize s) ^ "," ^ fmtInt (#maxClusterSize s) ^ "]"
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "Scale=" ^ fmtReal opts (#scale s)
          ^ alphaStr
          ^ " | QIC=" ^ fmtReal opts (#qic s)
          ^ " | QICu=" ^ fmtReal opts (#qicu s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  (* ---- 6. Econometrics ---- *)

  fun docIv (opts : print_options) (fit : Econometrics.iv_fit) : unit Pretty.doc =
    let
      val s = Econometrics.summary fit
      val rows = Econometrics.coefTable fit
      val kStr =
        case #kClass s of
          NONE => ""
        | SOME k => " | k=" ^ fmtReal opts k
      val hdr =
        Pretty.text (
          "IV Regression [" ^ #method s ^ "] (n=" ^ fmtInt (#n s)
          ^ ", rank=" ^ fmtInt (#rank s)
          ^ ", instruments=" ^ fmtInt (#nInstruments s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s) ^ ")")
      val stats =
        Pretty.text (
          "R2=" ^ fmtReal opts (#rSquared s)
          ^ " | Adj.R2=" ^ fmtReal opts (#adjRSquared s)
          ^ " | F=" ^ fmtReal opts (#fStat s) ^ " (p=" ^ fmtPVal opts (#fPValue s) ^ ")"
          ^ " | Sigma=" ^ fmtReal opts (#sigma s) ^ kStr)
    in
      joinLines [hdr, stats, coefTableDoc opts "t" rows]
    end

  fun docSystem (opts : print_options) (fit : Econometrics.system_fit) : unit Pretty.doc =
    let
      val s = Econometrics.systemSummary fit
      val rows = Econometrics.systemCoefTable fit
      val hdr =
        Pretty.text (
          "System Regression [" ^ #method s ^ "] (n=" ^ fmtInt (#n s)
          ^ ", eqs=" ^ fmtInt (#nEquations s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "System R2=" ^ fmtReal opts (#systemRSquared s)
          ^ " | Breusch-Pagan=" ^ fmtReal opts (#bpStat s)
          ^ " (df=" ^ fmtInt (#bpDf s) ^ ", p=" ^ fmtPVal opts (#bpPValue s) ^ ")")
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun docPanel (opts : print_options) (fit : Econometrics.panel_fit) : unit Pretty.doc =
    let
      val s = Econometrics.panelSummary fit
      val rows = Econometrics.panelCoefTable fit
      val hdr =
        Pretty.text (
          "Panel Regression [" ^ #method s ^ "] (n=" ^ fmtInt (#n s)
          ^ ", entities=" ^ fmtInt (#nEntities s)
          ^ ", rank=" ^ fmtInt (#rank s)
          ^ ", df_absorbed=" ^ fmtInt (#dfAbsorbed s)
          ^ ", df_resid=" ^ fmtInt (#dfResid s) ^ ")")
      val stats1 =
        Pretty.text (
          "R2=" ^ fmtReal opts (#rSquared s)
          ^ " | R2(within)=" ^ fmtReal opts (#rSquaredWithin s)
          ^ " | F=" ^ fmtReal opts (#fStat s) ^ " (p=" ^ fmtPVal opts (#fPValue s) ^ ")"
          ^ " | Sigma=" ^ fmtReal opts (#sigma s))
      val vcParts =
        (case #sigmaU s of NONE => [] | SOME v => ["sigma_u=" ^ fmtReal opts v])
        @ (case #sigmaA s of NONE => [] | SOME v => ["sigma_a=" ^ fmtReal opts v])
        @ (case #rho s of NONE => [] | SOME v => ["rho=" ^ fmtReal opts v])
      val extraLines =
        if List.null vcParts then [] else [Pretty.text (String.concatWith " | " vcParts)]
    in
      joinLines ([hdr, stats1] @ extraLines @ [coefTableDoc opts "t" rows])
    end

  fun docAb (opts : print_options) (fit : Econometrics.ab_fit) : unit Pretty.doc =
    let
      val s = Econometrics.abSummary fit
      val rows = Econometrics.abCoefTable fit
      val stepStr = if #twoStep s then "2-step" else "1-step"
      val hdr =
        Pretty.text (
          "Arellano-Bond Dynamic Panel (" ^ stepStr
          ^ ", nObs=" ^ fmtInt (#nObs s)
          ^ ", entities=" ^ fmtInt (#nEntities s)
          ^ ", instruments=" ^ fmtInt (#nInstruments s)
          ^ ", arLags=" ^ fmtInt (#arLags s) ^ ")")
      val stats = Pretty.text ("Sigma=" ^ fmtReal opts (#sigma s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  (* ---- 6b. Causal Inference ---- *)

  fun estimandStr (e : Causal.estimand) : string =
    case e of
      Causal.ATE => "ATE"
    | Causal.ATT => "ATT"

  fun docDiD (opts : print_options) (r : Causal.did2x2_result) : unit Pretty.doc =
    let
      val showCi = #showCi opts
      val showStars = #showStars opts
      val hdr =
        Pretty.text (
          "2x2 Difference-in-Differences (n=" ^ fmtInt (#n r)
          ^ ", treated=[" ^ fmtInt (#nTreatedPre r) ^ "/" ^ fmtInt (#nTreatedPost r) ^ "]"
          ^ ", control=[" ^ fmtInt (#nControlPre r) ^ "/" ^ fmtInt (#nControlPost r) ^ "])")
      val headers =
        ["Estimand", "Estimate", "Std. Error", "Stat", "p-value"]
        @ (if showCi then ["95% CI"] else [])
        @ (if showStars then [""] else [])
      val aligns =
        [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
        @ (if showCi then [AlignRight] else [])
        @ (if showStars then [AlignLeft] else [])
      val ciStr = "[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"
      val row =
        ["ATT", fmtReal opts (#att r), fmtReal opts (#se r),
         fmtReal opts (#stat r), fmtPVal opts (#pValue r)]
        @ (if showCi then [ciStr] else [])
        @ (if showStars then [sigStars (#pValue r)] else [])
      val tbl = makeTableDoc aligns headers [row]
    in
      if showStars then joinLines [hdr, tbl, Pretty.text (sigLegend opts)]
      else joinLines [hdr, tbl]
    end

  fun docEventStudy (opts : print_options) (r : Causal.event_study_result) : unit Pretty.doc =
    let
      val showCi = #showCi opts
      val showStars = #showStars opts
      val pt = #preTrendTest r
      val hdr =
        Pretty.text (
          "TWFE Event Study (n=" ^ fmtInt (#n r)
          ^ ", refPeriod=" ^ fmtInt (#refPeriod r) ^ ")")
      val preLine =
        Pretty.text (
          "Pre-trend test: stat=" ^ fmtReal opts (#stat pt)
          ^ " (df=" ^ fmtInt (#df pt)
          ^ ", p=" ^ fmtPVal opts (#pValue pt) ^ ")")
      val m = Vector.length (#periods r)
      val tblDoc =
        if m = 0 then Pretty.text "(no event-study periods)"
        else
          let
            val headers =
              ["Rel. Period", "Estimate", "Std. Error", "p-value"]
              @ (if showCi then ["95% CI"] else [])
              @ (if showStars then [""] else [])
            val aligns =
              [AlignRight, AlignRight, AlignRight, AlignRight]
              @ (if showCi then [AlignRight] else [])
              @ (if showStars then [AlignLeft] else [])
            val body =
              List.tabulate (m, fn i =>
                let
                  val p = Vector.sub (#periods r, i)
                  val est = RealVector.sub (#estimates r, i)
                  val se = RealVector.sub (#ses r, i)
                  val lo = RealVector.sub (#ciLo r, i)
                  val hi = RealVector.sub (#ciHi r, i)
                  val pv = RealVector.sub (#pValues r, i)
                in
                  [fmtInt p, fmtReal opts est, fmtReal opts se, fmtPVal opts pv]
                  @ (if showCi then ["[" ^ fmtReal opts lo ^ ", " ^ fmtReal opts hi ^ "]"] else [])
                  @ (if showStars then [sigStars pv] else [])
                end)
            val tbl = makeTableDoc aligns headers body
          in
            if showStars then joinLines [tbl, Pretty.text (sigLegend opts)] else tbl
          end
    in
      joinLines [hdr, preLine, tblDoc]
    end

  fun docCallawaySantAnna (opts : print_options) (r : Causal.cs_result) : unit Pretty.doc =
    let
      val showCi = #showCi opts
      val showStars = #showStars opts
      val hdr =
        Pretty.text (
          "Callaway-Sant'Anna Staggered DiD (units=" ^ fmtInt (#nUnits r)
          ^ ", uniformCritVal=" ^ fmtReal opts (#uniformCritVal r) ^ ")")
      val overallCi =
        if showCi then
          " | 95% CI=[" ^ fmtReal opts (#overallCiLo r) ^ ", " ^ fmtReal opts (#overallCiHi r) ^ "]"
        else ""
      val overallLine =
        Pretty.text (
          "Overall ATT=" ^ fmtReal opts (#overallAtt r)
          ^ " (SE=" ^ fmtReal opts (#overallSe r)
          ^ ", p=" ^ fmtPVal opts (#overallPValue r) ^ ")"
          ^ overallCi)
      val dyn = #dynamicAtt r
      val dynDoc =
        if Vector.length dyn = 0 then []
        else
          let
            val dHdr =
              ["Rel. Time", "ATT", "Std. Error"]
              @ (if showCi then ["Pointwise CI", "Uniform Band"] else [])
            val dAligns =
              [AlignRight, AlignRight, AlignRight]
              @ (if showCi then [AlignRight, AlignRight] else [])
            val dBody =
              List.tabulate (Vector.length dyn, fn i =>
                let val row = Vector.sub (dyn, i)
                in
                  [fmtInt (#relTime row), fmtReal opts (#att row), fmtReal opts (#se row)]
                  @ (if showCi then
                       ["[" ^ fmtReal opts (#ciLo row) ^ ", " ^ fmtReal opts (#ciHi row) ^ "]",
                        "[" ^ fmtReal opts (#uniformBandLo row) ^ ", " ^ fmtReal opts (#uniformBandHi row) ^ "]"]
                     else [])
                end)
          in
            [Pretty.text "Dynamic event-time ATT:", makeTableDoc dAligns dHdr dBody]
          end
      val gt = #attGt r
      val nGt = Vector.length gt
      val gtDoc =
        if nGt = 0 then []
        else
          let
            val shown = Int.min (nGt, 30)
            val gHdr =
              ["Group", "Time", "ATT", "Std. Error", "p-value"]
              @ (if showCi then ["95% CI", "Uniform Band"] else [])
              @ (if showStars then [""] else [])
            val gAligns =
              [AlignRight, AlignRight, AlignRight, AlignRight, AlignRight]
              @ (if showCi then [AlignRight, AlignRight] else [])
              @ (if showStars then [AlignLeft] else [])
            val gBody =
              List.tabulate (shown, fn i =>
                let val row = Vector.sub (gt, i)
                in
                  [fmtInt64 (#group row), fmtInt64 (#time row),
                   fmtReal opts (#att row), fmtReal opts (#se row),
                   fmtPVal opts (#pValue row)]
                  @ (if showCi then
                       ["[" ^ fmtReal opts (#ciLo row) ^ ", " ^ fmtReal opts (#ciHi row) ^ "]",
                        "[" ^ fmtReal opts (#uniformBandLo row) ^ ", " ^ fmtReal opts (#uniformBandHi row) ^ "]"]
                     else [])
                  @ (if showStars then [sigStars (#pValue row)] else [])
                end)
              @ (if nGt > shown then
                   [("... (" ^ fmtInt (nGt - shown) ^ " more)")
                    :: List.tabulate (List.length gHdr - 1, fn _ => "...")]
                 else [])
          in
            [Pretty.text "Cohort-time ATT(g, t):", makeTableDoc gAligns gHdr gBody]
          end
      val legend = if showStars andalso nGt > 0 then [Pretty.text (sigLegend opts)] else []
    in
      joinLines ([hdr, overallLine] @ dynDoc @ gtDoc @ legend)
    end

  fun docTreatmentEffect (opts : print_options) (r : Causal.treatment_effect) : unit Pretty.doc =
    let
      val showCi = #showCi opts
      val showStars = #showStars opts
      val estName = estimandStr (#estimand r)
      val hdr =
        Pretty.text (
          "Treatment Effect [" ^ estName ^ "] (n=" ^ fmtInt (#n r)
          ^ ", treated=" ^ fmtInt (#nTreated r)
          ^ ", control=" ^ fmtInt (#nControl r) ^ ")")
      val headers =
        ["Estimand", "Estimate", "Std. Error", "Stat", "p-value"]
        @ (if showCi then ["95% CI"] else [])
        @ (if showStars then [""] else [])
      val aligns =
        [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
        @ (if showCi then [AlignRight] else [])
        @ (if showStars then [AlignLeft] else [])
      val row =
        [estName, fmtReal opts (#estimate r), fmtReal opts (#se r),
         fmtReal opts (#stat r), fmtPVal opts (#pValue r)]
        @ (if showCi then ["[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"] else [])
        @ (if showStars then [sigStars (#pValue r)] else [])
      val tbl = makeTableDoc aligns headers [row]
    in
      if showStars then joinLines [hdr, tbl, Pretty.text (sigLegend opts)]
      else joinLines [hdr, tbl]
    end

  fun docMatch (opts : print_options) (r : Causal.match_result) : unit Pretty.doc =
    let
      val showCi = #showCi opts
      val showStars = #showStars opts
      val estName = estimandStr (#estimand r)
      val hdr =
        Pretty.text (
          "Propensity Score Matching [" ^ estName ^ "] (matched=" ^ fmtInt (#nMatched r)
          ^ ", unmatched=" ^ fmtInt (#nUnmatched r) ^ ")")
      val headers =
        ["Estimand", "Estimate", "Std. Error", "Stat", "p-value"]
        @ (if showCi then ["95% CI"] else [])
        @ (if showStars then [""] else [])
      val aligns =
        [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
        @ (if showCi then [AlignRight] else [])
        @ (if showStars then [AlignLeft] else [])
      val row =
        [estName, fmtReal opts (#estimate r), fmtReal opts (#se r),
         fmtReal opts (#stat r), fmtPVal opts (#pValue r)]
        @ (if showCi then ["[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"] else [])
        @ (if showStars then [sigStars (#pValue r)] else [])
      val tbl = makeTableDoc aligns headers [row]
    in
      if showStars then joinLines [hdr, tbl, Pretty.text (sigLegend opts)]
      else joinLines [hdr, tbl]
    end

  fun docRdd (opts : print_options) (r : Causal.rdd_result) : unit Pretty.doc =
    let
      val showCi = #showCi opts
      val showStars = #showStars opts
      val hdr =
        Pretty.text (
          "Regression Discontinuity (nLeft=" ^ fmtInt (#nLeft r)
          ^ ", nRight=" ^ fmtInt (#nRight r)
          ^ ", nEffLeft=" ^ fmtInt (#nEffLeft r)
          ^ ", nEffRight=" ^ fmtInt (#nEffRight r) ^ ")")
      val bwLine =
        Pretty.text (
          "bandwidth=" ^ fmtReal opts (#bandwidth r)
          ^ " | biasBandwidth=" ^ fmtReal opts (#biasBandwidth r))
      val headers =
        ["Method", "Estimate", "Std. Error", "Stat", "p-value"]
        @ (if showCi then ["95% CI"] else [])
        @ (if showStars then [""] else [])
      val aligns =
        [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
        @ (if showCi then [AlignRight] else [])
        @ (if showStars then [AlignLeft] else [])
      val convRow =
        ["Conventional", fmtReal opts (#estimate r), fmtReal opts (#se r),
         fmtReal opts (#stat r), fmtPVal opts (#pValue r)]
        @ (if showCi then ["[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"] else [])
        @ (if showStars then [sigStars (#pValue r)] else [])
      val robRow =
        ["Bias-Corrected Robust", fmtReal opts (#bcEstimate r), fmtReal opts (#robustSe r),
         fmtReal opts (#robustStat r), fmtPVal opts (#robustPValue r)]
        @ (if showCi then ["[" ^ fmtReal opts (#robustCiLo r) ^ ", " ^ fmtReal opts (#robustCiHi r) ^ "]"] else [])
        @ (if showStars then [sigStars (#robustPValue r)] else [])
      val tbl = makeTableDoc aligns headers [convRow, robRow]
    in
      if showStars then joinLines [hdr, bwLine, tbl, Pretty.text (sigLegend opts)]
      else joinLines [hdr, bwLine, tbl]
    end

  fun docMccrary (opts : print_options) (r : Causal.mccrary_result) : unit Pretty.doc =
    let
      val showStars = #showStars opts
      val hdr =
        Pretty.text (
          "McCrary Density Continuity Test (nLeft=" ^ fmtInt (#nLeft r)
          ^ ", nRight=" ^ fmtInt (#nRight r)
          ^ ", binSize=" ^ fmtReal opts (#binSize r)
          ^ ", bandwidth=" ^ fmtReal opts (#bandwidth r) ^ ")")
      val headers =
        ["Parameter", "Estimate", "Std. Error", "z", "p-value"]
        @ (if showStars then [""] else [])
      val aligns =
        [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight]
        @ (if showStars then [AlignLeft] else [])
      val row =
        ["theta", fmtReal opts (#theta r), fmtReal opts (#se r),
         fmtReal opts (#zStat r), fmtPVal opts (#pValue r)]
        @ (if showStars then [sigStars (#pValue r)] else [])
      val tbl = makeTableDoc aligns headers [row]
    in
      if showStars then joinLines [hdr, tbl, Pretty.text (sigLegend opts)]
      else joinLines [hdr, tbl]
    end

  fun docSynth (opts : print_options) (r : Causal.synth_result) : unit Pretty.doc =
    let
      val pStr =
        case #placeboPValue r of
          NONE => ""
        | SOME pv => " | placebo_p=" ^ fmtPVal opts pv
      val hdr =
        Pretty.text (
          "Synthetic Control (converged=" ^ fmtBool (#converged r)
          ^ ", avgPostEffect=" ^ fmtReal opts (#avgPostEffect r) ^ ")")
      val stats =
        Pretty.text (
          "preRMSPE=" ^ fmtReal opts (#preRmspe r)
          ^ " | postRMSPE=" ^ fmtReal opts (#postRmspe r)
          ^ " | ratio=" ^ fmtReal opts (#rmspeRatio r)
          ^ pStr)
      val wv = Tensor.toRealVector (Tensor.contiguous (#weights r))
      val nW = RealVector.length wv
      val maxShow = 25
      val shownW = Int.min (nW, maxShow)
      val wRows =
        List.tabulate (shownW, fn j =>
          ["Donor " ^ fmtInt (j + 1), fmtReal opts (RealVector.sub (wv, j))])
        @ (if nW > shownW then [["... (" ^ fmtInt (nW - shownW) ^ " more)", "..."]] else [])
      val wDoc =
        if nW = 0 then []
        else [Pretty.text "Donor weights:", makeTableDoc [AlignLeft, AlignRight] ["Donor", "Weight"] wRows]
      val postT = Tensor.toRealVector (Tensor.contiguous (#postTreated r))
      val postS = Tensor.toRealVector (Tensor.contiguous (#postSynth r))
      val effs = Tensor.toRealVector (Tensor.contiguous (#effects r))
      val pValOpt = Option.map (Tensor.toRealVector o Tensor.contiguous) (#periodPValues r)
      val nPost = RealVector.length postT
      val shownP = Int.min (nPost, maxShow)
      val pDoc =
        if nPost = 0 then []
        else
          let
            val hasP = Option.isSome pValOpt
            val pHdr = ["Post Period", "Treated", "Synthetic", "Effect"] @ (if hasP then ["p-value"] else [])
            val pAligns = [AlignRight, AlignRight, AlignRight, AlignRight] @ (if hasP then [AlignRight] else [])
            val pBody =
              List.tabulate (shownP, fn i =>
                let
                  val base =
                    [fmtInt (i + 1),
                     fmtReal opts (RealVector.sub (postT, i)),
                     fmtReal opts (RealVector.sub (postS, i)),
                     fmtReal opts (RealVector.sub (effs, i))]
                in
                  case pValOpt of
                    NONE => base
                  | SOME pv => base @ [fmtPVal opts (RealVector.sub (pv, i))]
                end)
              @ (if nPost > shownP then
                   [("... (" ^ fmtInt (nPost - shownP) ^ " more)")
                    :: List.tabulate (List.length pHdr - 1, fn _ => "...")]
                 else [])
          in
            [Pretty.text "Post-treatment effects:", makeTableDoc pAligns pHdr pBody]
          end
    in
      joinLines ([hdr, stats] @ wDoc @ pDoc)
    end

  (* ---- 7. Survival Analysis ---- *)

  fun docKm (opts : print_options) (fit : Survival.km_fit) : unit Pretty.doc =
    let
      val medStr =
        case #median fit of
          NONE => "NA"
        | SOME m => fmtReal opts m
      val hdr =
        Pretty.text (
          "Kaplan-Meier Survival Fit (n=" ^ fmtInt (#nTotal fit)
          ^ ", events=" ^ fmtInt (#nEvents fit)
          ^ ", median=" ^ medStr
          ^ ", confLevel=" ^ fmtReal opts (#confLevel fit) ^ ")")
      val tRv = Tensor.toRealVector (Tensor.contiguous (#times fit))
      val nrRv = Tensor.toRealVector (Tensor.contiguous (#nRisk fit))
      val neRv = Tensor.toRealVector (Tensor.contiguous (#nEvent fit))
      val ncRv = Tensor.toRealVector (Tensor.contiguous (#nCensor fit))
      val sRv = Tensor.toRealVector (Tensor.contiguous (#survival fit))
      val seRv = Tensor.toRealVector (Tensor.contiguous (#se fit))
      val loRv = Tensor.toRealVector (Tensor.contiguous (#ciLo fit))
      val hiRv = Tensor.toRealVector (Tensor.contiguous (#ciHi fit))
      val m = RealVector.length tRv
      val showCi = #showCi opts
      val headers =
        ["Time", "At Risk", "Events", "Censored", "Survival", "Std. Error"]
        @ (if showCi then ["CI"] else [])
      val aligns =
        [AlignRight, AlignRight, AlignRight, AlignRight, AlignRight, AlignRight]
        @ (if showCi then [AlignRight] else [])
      val maxShow = 25
      val shown = Int.min (m, maxShow)
      val trunc = m > shown
      fun mkRow i =
        let
          val base =
            [fmtReal opts (RealVector.sub (tRv, i)),
             fmtReal opts (RealVector.sub (nrRv, i)),
             fmtReal opts (RealVector.sub (neRv, i)),
             fmtReal opts (RealVector.sub (ncRv, i)),
             fmtReal opts (RealVector.sub (sRv, i)),
             fmtReal opts (RealVector.sub (seRv, i))]
        in
          if showCi then
            base @ ["[" ^ fmtReal opts (RealVector.sub (loRv, i))
                    ^ ", " ^ fmtReal opts (RealVector.sub (hiRv, i)) ^ "]"]
          else base
        end
      val rows =
        List.tabulate (shown, mkRow)
        @ (if trunc then
             [("... (" ^ fmtInt (m - shown) ^ " more)")
              :: List.tabulate (List.length headers - 1, fn _ => "...")]
           else [])
    in
      if m = 0 then hdr else joinLines [hdr, makeTableDoc aligns headers rows]
    end

  fun docCox (opts : print_options) (fit : Survival.cox_fit) : unit Pretty.doc =
    let
      val s = Survival.coxSummary fit
      val rows = Survival.coxCoefTable fit
      val hdr =
        Pretty.text (
          "Cox Proportional Hazards Model (n=" ^ fmtInt (#n s)
          ^ ", events=" ^ fmtInt (#nEvents s)
          ^ ", rank=" ^ fmtInt (#rank s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats1 =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | Null LogLik=" ^ fmtReal opts (#nullLogLik s)
          ^ " | Concordance=" ^ fmtReal opts (#concordance s)
          ^ " (SE=" ^ fmtReal opts (#concordanceSe s) ^ ")")
      val stats2 =
        Pretty.text (
          "LRT=" ^ fmtReal opts (#lrtStat s) ^ " (p=" ^ fmtPVal opts (#lrtPValue s) ^ ")"
          ^ " | Wald=" ^ fmtReal opts (#waldStat s) ^ " (p=" ^ fmtPVal opts (#waldPValue s) ^ ")"
          ^ " | Score=" ^ fmtReal opts (#scoreStat s) ^ " (p=" ^ fmtPVal opts (#scorePValue s) ^ ")")
      val showCi = #showCi opts
      val showStars = #showStars opts
      val tbl =
        if Vector.length rows = 0 then Pretty.text "(no covariates)"
        else
          let
            val headers =
              ["Term", "coef", "exp(coef)", "SE(coef)", "z", "p-value"]
              @ (if showCi then ["95% CI"] else [])
              @ (if showStars then [""] else [])
            val aligns =
              [AlignLeft, AlignRight, AlignRight, AlignRight, AlignRight, AlignRight]
              @ (if showCi then [AlignRight] else [])
              @ (if showStars then [AlignLeft] else [])
            val body =
              List.tabulate (Vector.length rows, fn i =>
                let val r = Vector.sub (rows, i)
                in
                  if #aliased r then
                    ["# " ^ #name r, "(aliased)", "NA", "NA", "NA", "NA"]
                    @ (if showCi then ["NA"] else [])
                    @ (if showStars then [""] else [])
                  else
                    let
                      val hr = Math.exp (#estimate r)
                      val ciStr = "[" ^ fmtReal opts (#ciLo r) ^ ", " ^ fmtReal opts (#ciHi r) ^ "]"
                    in
                      [#name r,
                       fmtReal opts (#estimate r),
                       fmtReal opts hr,
                       fmtReal opts (#se r),
                       fmtReal opts (#stat r),
                       fmtPVal opts (#pValue r)]
                      @ (if showCi then [ciStr] else [])
                      @ (if showStars then [sigStars (#pValue r)] else [])
                    end
                end)
            val tDoc = makeTableDoc aligns headers body
          in
            if showStars then joinLines [tDoc, Pretty.text (sigLegend opts)] else tDoc
          end
    in
      joinLines [hdr, stats1, stats2, tbl]
    end

  fun docFineGray (opts : print_options) (fit : Survival.fine_gray_fit) : unit Pretty.doc =
    let
      val s = Survival.fineGraySummary fit
      val rows = Survival.fineGrayCoefTable fit
      val hdr =
        Pretty.text (
          "Fine-Gray Subdistribution Hazard Model (cause=" ^ fmtInt (#cause s)
          ^ ", n=" ^ fmtInt (#n s)
          ^ ", causeEvents=" ^ fmtInt (#nEventsCause s)
          ^ ", competing=" ^ fmtInt (#nEventsCompeting s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | Null LogLik=" ^ fmtReal opts (#nullLogLik s)
          ^ " | Wald=" ^ fmtReal opts (#waldStat s) ^ " (p=" ^ fmtPVal opts (#waldPValue s) ^ ")")
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun aftDistName (d : Survival.aft_dist) : string =
    case d of
      Survival.AftWeibull => "Weibull"
    | Survival.AftExponential => "Exponential"
    | Survival.AftLogNormal => "LogNormal"
    | Survival.AftLogLogistic => "LogLogistic"
    | Survival.AftGenGamma => "GenGamma"

  fun docAft (opts : print_options) (fit : Survival.aft_fit) : unit Pretty.doc =
    let
      val s = Survival.aftSummary fit
      val rows = Survival.aftCoefTable fit
      val shpStr =
        case #shape s of
          NONE => ""
        | SOME q => " | shape=" ^ fmtReal opts q
      val hdr =
        Pretty.text (
          "Parametric AFT Model [" ^ aftDistName (#dist s) ^ "] (n=" ^ fmtInt (#n s)
          ^ ", events=" ^ fmtInt (#nEvents s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats1 =
        Pretty.text (
          "Scale=" ^ fmtReal opts (#scale s) ^ " (SE=" ^ fmtReal opts (#scaleSe s) ^ ")"
          ^ shpStr
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
      val stats2 =
        Pretty.text (
          "LRT=" ^ fmtReal opts (#lrtStat s) ^ " (p=" ^ fmtPVal opts (#lrtPValue s) ^ ")")
    in
      joinLines [hdr, stats1, stats2, coefTableDoc opts "z" rows]
    end

  fun docFrailty (opts : print_options) (fit : Survival.frailty_fit) : unit Pretty.doc =
    let
      val s = Survival.frailtySummary fit
      val rows = Survival.frailtyCoefTable fit
      val hdr =
        Pretty.text (
          "Shared Gamma Frailty Cox Model (n=" ^ fmtInt (#n s)
          ^ ", events=" ^ fmtInt (#nEvents s)
          ^ ", clusters=" ^ fmtInt (#nClusters s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "theta=" ^ fmtReal opts (#theta s) ^ " (SE=" ^ fmtReal opts (#thetaSe s) ^ ")"
          ^ " | df_eff=" ^ fmtReal opts (#dfEff s)
          ^ " | Marginal LogLik=" ^ fmtReal opts (#marginalLogLik s)
          ^ " | Frailty LRT=" ^ fmtReal opts (#lrtFrailtyStat s) ^ " (p=" ^ fmtPVal opts (#lrtFrailtyPValue s) ^ ")")
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  (* ---- 8. Time Series Models ---- *)

  fun docArima (opts : print_options) (fit : TimeSeries.arima_fit) : unit Pretty.doc =
    let
      val s = TimeSeries.arimaSummary fit
      val rows = TimeSeries.arimaCoefTable fit
      val ord = #order s
      val seas = #seasonal s
      val hdr =
        Pretty.text (
          "SARIMAX(" ^ fmtInt (#p ord) ^ "," ^ fmtInt (#d ord) ^ "," ^ fmtInt (#q ord) ^ ")"
          ^ "(" ^ fmtInt (#P seas) ^ "," ^ fmtInt (#D seas) ^ "," ^ fmtInt (#Q seas) ^ ")"
          ^ "[" ^ fmtInt (#s seas) ^ "] (n=" ^ fmtInt (#n s)
          ^ ", nEff=" ^ fmtInt (#nEff s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "sigma2=" ^ fmtReal opts (#sigma2 s)
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | AICc=" ^ fmtReal opts (#aicc s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun etsSpecStr (e : TimeSeries.ets_error, t : TimeSeries.ets_trend, s : TimeSeries.ets_seasonal) : string =
    let
      val eCh = case e of TimeSeries.EtsAdd => "A" | TimeSeries.EtsMul => "M"
      val tCh =
        case t of
          TimeSeries.EtsTrendNone => "N"
        | TimeSeries.EtsTrendAdd => "A"
        | TimeSeries.EtsTrendAddDamped => "Ad"
      val sCh =
        case s of
          TimeSeries.EtsSeasNone => "N"
        | TimeSeries.EtsSeasAdd => "A"
        | TimeSeries.EtsSeasMul => "M"
    in
      "ETS(" ^ eCh ^ "," ^ tCh ^ "," ^ sCh ^ ")"
    end

  fun docEts (opts : print_options) (fit : TimeSeries.ets_fit) : unit Pretty.doc =
    let
      val s = TimeSeries.etsSummary fit
      val hdr =
        Pretty.text (
          etsSpecStr (#error s, #trend s, #seasonal s)
          ^ " (period=" ^ fmtInt (#period s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val pParts =
        ["alpha=" ^ fmtReal opts (#alpha s)]
        @ (case #beta s of NONE => [] | SOME b => ["beta=" ^ fmtReal opts b])
        @ (case #gamma s of NONE => [] | SOME g => ["gamma=" ^ fmtReal opts g])
        @ (case #phi s of NONE => [] | SOME ph => ["phi=" ^ fmtReal opts ph])
      val paramsLine = Pretty.text (String.concatWith " | " pParts)
      val stats =
        Pretty.text (
          "sigma2=" ^ fmtReal opts (#sigma2 s)
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | AICc=" ^ fmtReal opts (#aicc s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, paramsLine, stats]
    end

  fun docVar (opts : print_options) (fit : TimeSeries.var_fit) : unit Pretty.doc =
    let
      val s = TimeSeries.varSummary fit
      val c = TimeSeries.varCoefs fit
      val k = #k s
      val labels = List.tabulate (k, fn i => "y" ^ fmtInt (i + 1))
      val hdr =
        Pretty.text (
          "VAR(" ^ fmtInt (#lags s) ^ ") (k=" ^ fmtInt k
          ^ ", nObs=" ^ fmtInt (#nObs s)
          ^ ", stable=" ^ fmtBool (#isStable s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s)
          ^ " | HQIC=" ^ fmtReal opts (#hqic s)
          ^ " | FPE=" ^ fmtReal opts (#fpe s))
      val covDoc = matrixDoc opts "Residual covariance matrix:" labels labels (#cov c)
    in
      joinLines [hdr, stats, covDoc]
    end

  fun docSvar (opts : print_options) (fit : TimeSeries.svar_fit) : unit Pretty.doc =
    let
      val m = TimeSeries.svarMats fit
      val k = case Tensor.shape (#impact m) of [r, _] => r | _ => 0
      val labels = List.tabulate (k, fn i => "y" ^ fmtInt (i + 1))
      val hdr = Pretty.text ("Structural VAR (k=" ^ fmtInt k ^ ", LogLik=" ^ fmtReal opts (#logLik m) ^ ")")
      val impDoc = matrixDoc opts "Impact matrix (A^{-1} B):" labels labels (#impact m)
    in
      joinLines [hdr, impDoc]
    end

  fun docVecm (opts : print_options) (fit : TimeSeries.vecm_fit) : unit Pretty.doc =
    let
      val s = TimeSeries.vecmSummary fit
      val k = #k s
      val r = #rank s
      val rowLabs = List.tabulate (k, fn i => "y" ^ fmtInt (i + 1))
      val rLabs = List.tabulate (r, fn i => "ec" ^ fmtInt (i + 1))
      val hdr =
        Pretty.text (
          "VECM(lags=" ^ fmtInt (#lags s) ^ ", rank=" ^ fmtInt r
          ^ ", k=" ^ fmtInt k ^ ", nObs=" ^ fmtInt (#nObs s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
      val betaDoc = matrixDoc opts "Cointegrating vectors (beta):" rowLabs rLabs (#beta s)
      val alphaDoc = matrixDoc opts "Loading matrix (alpha):" rowLabs rLabs (#alpha s)
    in
      joinLines [hdr, stats, betaDoc, alphaDoc]
    end

  fun garchModelName (m : TimeSeries.garch_model) : string =
    case m of
      TimeSeries.Garch => "GARCH"
    | TimeSeries.Egarch => "EGARCH"
    | TimeSeries.GjrGarch => "GJR-GARCH"
    | TimeSeries.Aparch => "APARCH"

  fun garchDistName (d : TimeSeries.garch_dist) : string =
    case d of
      TimeSeries.InnovNormal => "Normal"
    | TimeSeries.InnovStudentT => "Student-t"
    | TimeSeries.InnovSkewT => "Skew-t"
    | TimeSeries.InnovGed => "GED"

  fun docGarch (opts : print_options) (fit : TimeSeries.garch_fit) : unit Pretty.doc =
    let
      val s = TimeSeries.garchSummary fit
      val rows = TimeSeries.garchCoefTable fit
      val hdr =
        Pretty.text (
          garchModelName (#model s) ^ "(" ^ fmtInt (#p s) ^ "," ^ fmtInt (#q s) ^ ")"
          ^ " [" ^ garchDistName (#dist s) ^ "] (n=" ^ fmtInt (#n s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s)
          ^ " | Persistence=" ^ fmtReal opts (#persistence s))
    in
      joinLines [hdr, stats, coefTableDoc opts "z" rows]
    end

  fun docDccGarch (opts : print_options) (fit : TimeSeries.dcc_garch_fit) : unit Pretty.doc =
    let
      val s = TimeSeries.dccSummary fit
      val aRv = Tensor.toRealVector (Tensor.contiguous (#dccAlpha s))
      val bRv = Tensor.toRealVector (Tensor.contiguous (#dccBeta s))
      val aStr =
        "[" ^ String.concatWith ", "
          (List.tabulate (RealVector.length aRv, fn i => fmtReal opts (RealVector.sub (aRv, i)))) ^ "]"
      val bStr =
        "[" ^ String.concatWith ", "
          (List.tabulate (RealVector.length bRv, fn i => fmtReal opts (RealVector.sub (bRv, i)))) ^ "]"
      val hdr =
        Pretty.text (
          "DCC-GARCH (k=" ^ fmtInt (#k s) ^ ", n=" ^ fmtInt (#n s)
          ^ ", converged=" ^ fmtBool (#converged s) ^ ")")
      val stats =
        Pretty.text (
          "dccAlpha=" ^ aStr ^ " | dccBeta=" ^ bStr
          ^ " | LogLik=" ^ fmtReal opts (#logLik s)
          ^ " | AIC=" ^ fmtReal opts (#aic s)
          ^ " | BIC=" ^ fmtReal opts (#bic s))
    in
      joinLines [hdr, stats]
    end

  (* ---- 9. Bayesian MCMC & Diagnostics ---- *)

  fun docMcmcSummary (opts : print_options) (rows : McmcDiag.param_summary vector) : unit Pretty.doc =
    if Vector.length rows = 0 then Pretty.text "(empty MCMC summary)"
    else
      let
        val showCi = #showCi opts
        val headers =
          ["Param", "Mean", "SD"]
          @ (if showCi then ["HDI Lo", "HDI Hi"] else [])
          @ ["Median", "MCSE", "ESS Bulk", "ESS Tail", "R-hat"]
        val aligns =
          [AlignLeft, AlignRight, AlignRight]
          @ (if showCi then [AlignRight, AlignRight] else [])
          @ [AlignRight, AlignRight, AlignRight, AlignRight, AlignRight]
        val body =
          List.tabulate (Vector.length rows, fn i =>
            let val r = Vector.sub (rows, i)
            in
              [#name r, fmtReal opts (#mean r), fmtReal opts (#sd r)]
              @ (if showCi then [fmtReal opts (#hdiLo r), fmtReal opts (#hdiHi r)] else [])
              @ [fmtReal opts (#median r),
                 fmtReal opts (#mcseMean r),
                 fmtReal opts (#essBulk r),
                 fmtReal opts (#essTail r),
                 fmtReal opts (#rHat r)]
            end)
      in
        makeTableDoc aligns headers body
      end

  fun docInferenceData (opts : print_options) (idata : Mcmc.inference_data) : unit Pretty.doc =
    let
      val nChains = #nChains idata
      val nDraws = #nDraws idata
      val vars = #posterior idata
      val hdr =
        Pretty.text (
          "InferenceData (chains=" ^ fmtInt nChains
          ^ ", draws=" ^ fmtInt nDraws
          ^ ", parameters=" ^ fmtInt (List.length vars) ^ ")")
      val statsLines =
        case #sampleStats idata of
          NONE => []
        | SOME ss =>
            let
              val divMask = Tensor.toVector (Tensor.contiguous (#divergent ss))
              val nDiv = Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 divMask
              val accRv = Tensor.toRealVector (Tensor.contiguous (#acceptStat ss))
              val mAcc = RealVector.length accRv
              val meanAcc =
                if mAcc = 0 then 0.0
                else
                  let
                    fun sumAcc (i, s) =
                      if i >= mAcc then s else sumAcc (i + 1, s + RealVector.sub (accRv, i))
                  in
                    sumAcc (0, 0.0) / Real.fromInt mAcc
                  end
            in
              [Pretty.text (
                 "Sampler diagnostics: divergences=" ^ fmtInt nDiv
                 ^ " | mean_accept=" ^ fmtReal opts meanAcc)]
            end
      val bodyDoc =
        if nDraws >= 4 andalso not (List.null vars) then
          (docMcmcSummary opts (McmcDiag.summarize {hdiProb = 0.94} idata)
           handle _ =>
             let
               val pRows =
                 List.map (fn (nm, t) =>
                   let
                     val shpStr =
                       "[" ^ String.concatWith "," (List.map fmtInt (Tensor.shape t)) ^ "]"
                   in
                     [nm, shpStr]
                   end) vars
             in
               makeTableDoc [AlignLeft, AlignLeft] ["Param", "Shape"] pRows
             end)
        else
          let
            val pRows =
              List.map (fn (nm, t) =>
                let
                  val shpStr = "[" ^ String.concatWith "," (List.map fmtInt (Tensor.shape t)) ^ "]"
                in
                  [nm, shpStr]
                end) vars
          in
            if List.null pRows then Pretty.text "(no posterior variables)"
            else makeTableDoc [AlignLeft, AlignLeft] ["Param", "Shape"] pRows
          end
    in
      joinLines ([hdr] @ statsLines @ [bodyDoc])
    end

  fun docLoo (opts : print_options) (loo : McmcDiag.loo_result) : unit Pretty.doc =
    let
      val kv = Tensor.toRealVector (Tensor.contiguous (#paretoK loo))
      val nObs = RealVector.length kv
      fun countRange (i, c0, c1, c2, c3) =
        if i >= nObs then (c0, c1, c2, c3)
        else
          let val k = RealVector.sub (kv, i)
          in
            if k <= 0.5 then countRange (i + 1, c0 + 1, c1, c2, c3)
            else if k <= 0.7 then countRange (i + 1, c0, c1 + 1, c2, c3)
            else if k <= 1.0 then countRange (i + 1, c0, c1, c2 + 1, c3)
            else countRange (i + 1, c0, c1, c2, c3 + 1)
          end
      val (nGood, nOk, nBad, nVeryBad) = countRange (0, 0, 0, 0, 0)
      fun pct k =
        if nObs = 0 then "0.0%"
        else fmtReal opts (100.0 * Real.fromInt k / Real.fromInt nObs) ^ "%"
      val hdr =
        Pretty.text (
          "PSIS-LOO-CV (nObs=" ^ fmtInt nObs
          ^ ", bad_k=" ^ fmtInt (#badKCount loo) ^ ")")
      val metrics =
        makeTableDoc [AlignLeft, AlignRight, AlignRight]
          ["Metric", "Estimate", "SE"]
          [["elpd_loo", fmtReal opts (#elpdLoo loo), fmtReal opts (#se loo)],
           ["p_loo", fmtReal opts (#pLoo loo), ""],
           ["looic", fmtReal opts (#looIc loo), fmtReal opts (2.0 * #se loo)]]
      val kTbl =
        makeTableDoc [AlignLeft, AlignRight, AlignRight]
          ["Pareto-k range", "Count", "Pct"]
          [["(-inf, 0.5] (good)", fmtInt nGood, pct nGood],
           ["(0.5, 0.7]  (ok)", fmtInt nOk, pct nOk],
           ["(0.7, 1.0]  (bad)", fmtInt nBad, pct nBad],
           ["(1.0, inf)  (very bad)", fmtInt nVeryBad, pct nVeryBad]]
    in
      joinLines [hdr, metrics, Pretty.text "Pareto-k diagnostics:", kTbl]
    end

  (* ---- 10. Renderers ---- *)

  fun render (width : int) (doc : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, Int.min (10000, width))) doc

  fun renderWithOpts (opts : print_options) (doc : unit Pretty.doc) : string =
    Pretty.render (clampWidth opts) doc

  fun renderTest opts res = renderWithOpts opts (docTest opts res)
  fun renderOls opts fit = renderWithOpts opts (docOls opts fit)
  fun renderRobust opts fit = renderWithOpts opts (docRobust opts fit)
  fun renderQuantile opts fit = renderWithOpts opts (docQuantile opts fit)
  fun renderGlm opts fit = renderWithOpts opts (docGlm opts fit)
  fun renderGam opts fit = renderWithOpts opts (docGam opts fit)
  fun renderLmer opts fit = renderWithOpts opts (docLmer opts fit)
  fun renderGlmer opts fit = renderWithOpts opts (docGlmer opts fit)
  fun renderGee opts fit = renderWithOpts opts (docGee opts fit)
  fun renderIv opts fit = renderWithOpts opts (docIv opts fit)
  fun renderPanel opts fit = renderWithOpts opts (docPanel opts fit)
  fun renderDiD opts res = renderWithOpts opts (docDiD opts res)
  fun renderEventStudy opts res = renderWithOpts opts (docEventStudy opts res)
  fun renderCallawaySantAnna opts res = renderWithOpts opts (docCallawaySantAnna opts res)
  fun renderTreatmentEffect opts res = renderWithOpts opts (docTreatmentEffect opts res)
  fun renderMatch opts res = renderWithOpts opts (docMatch opts res)
  fun renderRdd opts res = renderWithOpts opts (docRdd opts res)
  fun renderMccrary opts res = renderWithOpts opts (docMccrary opts res)
  fun renderSynth opts res = renderWithOpts opts (docSynth opts res)
  fun renderKm opts fit = renderWithOpts opts (docKm opts fit)
  fun renderCox opts fit = renderWithOpts opts (docCox opts fit)
  fun renderAft opts fit = renderWithOpts opts (docAft opts fit)
  fun renderArima opts fit = renderWithOpts opts (docArima opts fit)
  fun renderVar opts fit = renderWithOpts opts (docVar opts fit)
  fun renderGarch opts fit = renderWithOpts opts (docGarch opts fit)
  fun renderInferenceData opts idata = renderWithOpts opts (docInferenceData opts idata)
  fun renderMcmcSummary opts rows = renderWithOpts opts (docMcmcSummary opts rows)
  fun renderLoo opts loo = renderWithOpts opts (docLoo opts loo)

  (* ---- 11. Stargazer Side-by-Side Comparison Tables ---- *)

  type extracted_model = {
    label : string,
    coefs : Regression.coef_row vector,
    n : int,
    r2 : real option,
    adjR2 : real option,
    logLik : real option,
    aic : real option,
    bic : real option
  }

  fun extractModel (label : string, m : stargazer_model) : extracted_model =
    case m of
      StargazerOls fit =>
        let val s = Regression.summary fit
        in
          {label = label,
           coefs = Regression.coefTable fit,
           n = #n s,
           r2 = SOME (#rSquared s),
           adjR2 = SOME (#adjRSquared s),
           logLik = SOME (#logLik s),
           aic = SOME (#aic s),
           bic = SOME (#bic s)}
        end
    | StargazerGlm fit =>
        let val s = Glm.summary fit
        in
          {label = label,
           coefs = Glm.coefTable fit,
           n = #n s,
           r2 = SOME (#pseudoR2McFadden s),
           adjR2 = NONE,
           logLik = SOME (#logLik s),
           aic = SOME (#aic s),
           bic = SOME (#bic s)}
        end
    | StargazerGam fit =>
        let val s = Gam.summary fit
        in
          {label = label,
           coefs = Gam.coefTable fit,
           n = #n s,
           r2 = SOME (#devianceExplained s),
           adjR2 = NONE,
           logLik = SOME (#logLik s),
           aic = SOME (#aic s),
           bic = SOME (#bic s)}
        end
    | StargazerLmer fit =>
        let
          val s = MixedEffects.summaryLmer fit
          val fe = MixedEffects.fixedEffects MixedEffects.DfAsymptotic fit
          val coefs =
            Vector.map (fn r =>
              {name = #name r,
               estimate = #estimate r,
               se = #se r,
               stat = #stat r,
               pValue = #pValue r,
               ciLo = #ciLo r,
               ciHi = #ciHi r,
               aliased = false}) fe
        in
          {label = label,
           coefs = coefs,
           n = #n s,
           r2 = NONE,
           adjR2 = NONE,
           logLik = SOME (#logLik s),
           aic = SOME (#aic s),
           bic = SOME (#bic s)}
        end
    | StargazerIv fit =>
        let val s = Econometrics.summary fit
        in
          {label = label,
           coefs = Econometrics.coefTable fit,
           n = #n s,
           r2 = SOME (#rSquared s),
           adjR2 = SOME (#adjRSquared s),
           logLik = NONE,
           aic = NONE,
           bic = NONE}
        end
    | StargazerPanel fit =>
        let val s = Econometrics.panelSummary fit
        in
          {label = label,
           coefs = Econometrics.panelCoefTable fit,
           n = #n s,
           r2 = SOME (#rSquared s),
           adjR2 = SOME (#rSquaredWithin s),
           logLik = NONE,
           aic = NONE,
           bic = NONE}
        end
    | StargazerCox fit =>
        let val s = Survival.coxSummary fit
        in
          {label = label,
           coefs = Survival.coxCoefTable fit,
           n = #n s,
           r2 = NONE,
           adjR2 = NONE,
           logLik = SOME (#logLik s),
           aic = NONE,
           bic = NONE}
        end

  fun findTerm (term : string) (coefs : Regression.coef_row vector) : Regression.coef_row option =
    let
      val k = Vector.length coefs
      fun lp i =
        if i >= k then NONE
        else
          let val r = Vector.sub (coefs, i)
          in if #name r = term then SOME r else lp (i + 1) end
    in
      lp 0
    end

  fun collectTerms (ms : extracted_model list) : string list =
    let
      fun mem (_, []) = false
        | mem (x, y :: ys) = x = y orelse mem (x, ys)
      fun addModel (m : extracted_model, acc : string list) : string list =
        let
          val c = #coefs m
          val k = Vector.length c
          fun lp (i, a) =
            if i >= k then a
            else
              let val nm = #name (Vector.sub (c, i))
              in lp (i + 1, if mem (nm, a) then a else nm :: a) end
        in
          lp (0, acc)
        end
    in
      List.rev (List.foldl addModel [] ms)
    end

  fun escapeLatex (s : string) : string =
    String.translate (fn c =>
      case c of
        #"\\" => "\\textbackslash{}"
      | #"_" => "\\_"
      | #"%" => "\\%"
      | #"&" => "\\&"
      | #"$" => "\\$"
      | #"#" => "\\#"
      | #"{" => "\\{"
      | #"}" => "\\}"
      | #"^" => "\\textasciicircum{}"
      | #"~" => "\\textasciitilde{}"
      | #"<" => "\\textless{}"
      | #">" => "\\textgreater{}"
      | _ => String.str c) (sanitizeText s)

  fun escapeHtml (s : string) : string =
    String.translate (fn c =>
      case c of
        #"&" => "&amp;"
      | #"<" => "&lt;"
      | #">" => "&gt;"
      | #"\"" => "&quot;"
      | #"'" => "&#39;"
      | _ => String.str c) (sanitizeText s)

  fun escapeMarkdown (s : string) : string =
    String.translate (fn c =>
      case c of
        #"|" => "\\|"
      | _ => String.str c) (sanitizeText s)

  fun stargazerWith (opts : print_options)
                    (format : table_format)
                    (models : (string * stargazer_model) list) : string =
    if List.null models then
      StatsError.fail (StatsError.EmptyData, "stargazer requires at least one model")
    else
      let
        val () =
          List.app (fn (nm, _) =>
            if nm = "" then
              StatsError.fail (StatsError.InvalidInput, "stargazer model label cannot be empty")
            else ()) models
        val extracted = List.map extractModel models
        val terms = collectTerms extracted
        val showStars = #showStars opts

        fun starsLatex s =
          if s = "" then "" else "$^{" ^ s ^ "}$"

        fun coefPairRows (term : string) : (string * string list) * (string * string list) =
          let
            fun estCell (m : extracted_model) : string =
              case findTerm term (#coefs m) of
                NONE => ""
              | SOME r =>
                  if #aliased r then "(aliased)"
                  else
                    let val st = if showStars then sigStars (#pValue r) else ""
                    in fmtReal opts (#estimate r) ^ st end
            fun seCell (m : extracted_model) : string =
              case findTerm term (#coefs m) of
                NONE => ""
              | SOME r =>
                  if #aliased r then ""
                  else "(" ^ fmtReal opts (#se r) ^ ")"
          in
            ((term, List.map estCell extracted), ("", List.map seCell extracted))
          end

        fun coefPairRowsLatex (term : string) : (string * string list) * (string * string list) =
          let
            fun estCell (m : extracted_model) : string =
              case findTerm term (#coefs m) of
                NONE => ""
              | SOME r =>
                  if #aliased r then "(aliased)"
                  else
                    let val st = if showStars then starsLatex (sigStars (#pValue r)) else ""
                    in escapeLatex (fmtReal opts (#estimate r)) ^ st end
            fun seCell (m : extracted_model) : string =
              case findTerm term (#coefs m) of
                NONE => ""
              | SOME r =>
                  if #aliased r then ""
                  else "(" ^ escapeLatex (fmtReal opts (#se r)) ^ ")"
          in
            ((escapeLatex term, List.map estCell extracted), ("", List.map seCell extracted))
          end

        val bodyPairs = List.map coefPairRows terms
        val bodyRows =
          List.concat (List.map (fn ((l1, cs1), (l2, cs2)) => [l1 :: cs1, l2 :: cs2]) bodyPairs)

        fun anySome (sel : extracted_model -> real option) : bool =
          List.exists (fn m => Option.isSome (sel m)) extracted

        fun optRow (lbl : string, sel : extracted_model -> real option) : string list list =
          if not (anySome sel) then []
          else
            [lbl :: List.map (fn m =>
              case sel m of
                NONE => ""
              | SOME v => fmtReal opts v) extracted]

        val footerRows =
          ("N" :: List.map (fn m => fmtInt (#n m)) extracted)
          :: (optRow ("R2", #r2)
              @ optRow ("Adj. R2", #adjR2)
              @ optRow ("LogLik", #logLik)
              @ optRow ("AIC", #aic)
              @ optRow ("BIC", #bic))

        val colHeaders = "" :: List.map #label extracted
        val nCols = List.length colHeaders
      in
        case format of
          FormatAscii =>
            let
              val cleanColHeaders = List.map sanitizeText colHeaders
              val cleanBodyRows = List.map (List.map sanitizeText) bodyRows
              val cleanFooterRows = List.map (List.map sanitizeText) footerRows
              val allRows = cleanColHeaders :: (cleanBodyRows @ cleanFooterRows)
              val widthsArr = Array.array (nCols, 0)
              fun updRow cells =
                let
                  fun lp (_, []) = ()
                    | lp (c, s :: ss) =
                        (if c < nCols then
                           let val w = dispWidth s
                           in if w > Array.sub (widthsArr, c) then Array.update (widthsArr, c, w) else () end
                         else ();
                         lp (c + 1, ss))
                in lp (0, cells) end
              val () = List.app updRow allRows
              val widths = List.tabulate (nCols, fn c => Array.sub (widthsArr, c))
              val totalW =
                List.foldl (fn (w, a) => w + a) 0 widths + 3 * (nCols - 1) + 2
              val dblRule = repeatStr (totalW, "=")
              val sglRule = repeatStr (totalW, "-")
              fun fmtRow cells =
                let
                  fun lp (_, [], []) = []
                    | lp (c, w :: ws, s :: ss) =
                        (if c = 0 then padRight (w, s) else padLeft (w, s))
                        :: lp (c + 1, ws, ss)
                    | lp _ = []
                in
                  " " ^ String.concatWith "   " (lp (0, widths, cells)) ^ " "
                end
              val lines =
                [dblRule, fmtRow cleanColHeaders, sglRule]
                @ List.map fmtRow cleanBodyRows
                @ [sglRule]
                @ List.map fmtRow cleanFooterRows
                @ [dblRule]
                @ (if showStars then ["Note: *** p < 0.001, ** p < 0.01, * p < 0.05"] else [])
            in
              String.concatWith "\n" lines
            end
        | FormatMarkdown =>
            let
              fun mdRow cells = "| " ^ String.concatWith " | " (List.map escapeMarkdown cells) ^ " |"
              val hdr = mdRow ("Term" :: List.map #label extracted)
              val sep =
                "| " ^ String.concatWith " | " (":---" :: List.map (fn _ => "---:") extracted) ^ " |"
              val bLines = List.map mdRow bodyRows
              val fLines = List.map mdRow footerRows
              val note =
                if showStars then ["", "*Note: `***` p < 0.001, `**` p < 0.01, `*` p < 0.05*"]
                else []
            in
              String.concatWith "\n" ([hdr, sep] @ bLines @ fLines @ note)
            end
        | FormatLatex =>
            let
              val colSpec = "l" ^ String.concat (List.tabulate (List.length extracted, fn _ => "c"))
              val lHdr =
                " & " ^ String.concatWith " & " (List.map (escapeLatex o #label) extracted) ^ " \\\\"
              val lBodyPairs = List.map coefPairRowsLatex terms
              val lBodyRows =
                List.concat (List.map (fn ((l1, cs1), (l2, cs2)) => [l1 :: cs1, l2 :: cs2]) lBodyPairs)
              fun texRow cells = String.concatWith " & " cells ^ " \\\\"
              val lBodyLines = List.map texRow lBodyRows
              val lFooterRows =
                List.map (fn row => List.map escapeLatex row) footerRows
              val lFooterLines = List.map texRow lFooterRows
              val nSpan = fmtInt nCols
              val noteLines =
                if showStars then
                  ["\\multicolumn{" ^ nSpan ^ "}{l}{\\footnotesize $^{***}p<0.001$; $^{**}p<0.01$; $^{*}p<0.05$} \\\\"]
                else []
              val allLines =
                ["\\begin{tabular}{" ^ colSpec ^ "}",
                 "\\hline\\hline",
                 lHdr,
                 "\\hline"]
                @ lBodyLines
                @ ["\\hline"]
                @ lFooterLines
                @ ["\\hline\\hline"]
                @ noteLines
                @ ["\\end{tabular}"]
            in
              String.concatWith "\n" allLines
            end
        | FormatHtml =>
            let
              fun th s = "<th>" ^ escapeHtml s ^ "</th>"
              fun td s = "<td>" ^ escapeHtml s ^ "</td>"
              fun tr cells = "  <tr>" ^ String.concat (List.map td cells) ^ "</tr>"
              val hdr = "  <tr>" ^ String.concat (List.map th ("Term" :: List.map #label extracted)) ^ "</tr>"
              val bLines = List.map tr bodyRows
              val fLines = List.map tr footerRows
              val noteLine =
                if showStars then
                  ["  <tr><td colspan=\"" ^ fmtInt nCols ^ "\"><em>*** p &lt; 0.001, ** p &lt; 0.01, * p &lt; 0.05</em></td></tr>"]
                else []
              val allLines =
                ["<table>",
                 "<thead>",
                 hdr,
                 "</thead>",
                 "<tbody>"]
                @ bLines
                @ ["</tbody>",
                   "<tfoot>"]
                @ fLines
                @ noteLine
                @ ["</tfoot>",
                   "</table>"]
            in
              String.concatWith "\n" allLines
            end
      end

  fun stargazer (format : table_format)
                (models : (string * stargazer_model) list) : string =
    stargazerWith defaultOptions format models
end
