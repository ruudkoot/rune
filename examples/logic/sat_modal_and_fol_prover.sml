(* Standalone Rune-only example: Propositional SAT solving (DPLL, CDCL with
   verified RUP proofs, and canonical ROBDD model counting across Pigeonhole
   PHP(3,2)/PHP(4,3)/PHP(5,4) and N-Queens), Modal Logic K/D/T/B/K4/S4/S5/K_n
   decision procedures with finite Kripke countermodel extraction and Standard
   Translation cross-check against FOL, First-Order Automated Theorem Proving
   (Given-Clause Superposition for Group theory and Ordered Resolution for
   Pelletier theorems including Schubert's Steamroller) with verified refutation
   DAGs, Rocq .v and Graphviz DOT proof export, and a publication-grade 2x2
   figure combining lib/draw (Kripke countermodel diagram) and lib/plot ->
   validated PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure SatModalAndFolProverExample =
struct
  structure G2 = Geom2d
  structure P = DrawPath

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("sat_modal_and_fol_prover failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun hasBytesPrefix (v : Word8Vector.vector, expected : Word8.word list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, w :: rest) =
            i < Word8Vector.length v
            andalso Word8Vector.sub (v, i) = w
            andalso lp (i + 1, rest)
    in
      lp (0, expected)
    end

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun imageLumaVariance (img : Image.t) : real =
    let
      val w = Image.width img
      val h = Image.height img
      val stepX = Int.max (1, w div 80)
      val stepY = Int.max (1, h div 60)
      fun scanY (y, n, s1, s2) =
        if y >= h then (n, s1, s2)
        else
          let
            fun scanX (x, cn, cs1, cs2) =
              if x >= w then (cn, cs1, cs2)
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val luma =
                    0.299 * Real.fromInt (Word8.toInt r)
                    + 0.587 * Real.fromInt (Word8.toInt g)
                    + 0.114 * Real.fromInt (Word8.toInt b)
                in
                  scanX (x + stepX, cn + 1, cs1 + luma, cs2 + luma * luma)
                end
            val (n1, s1', s2') = scanX (0, n, s1, s2)
          in
            scanY (y + stepY, n1, s1', s2')
          end
      val (cnt, sum1, sum2) = scanY (0, 0, 0.0, 0.0)
    in
      if cnt < 2 then 0.0
      else
        let val mu = sum1 / Real.fromInt cnt
        in Real.max (0.0, sum2 / Real.fromInt cnt - mu * mu) end
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => String.isPrefix "Latin Modern" (#family fi)) (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  (* ---- SAT Benchmark Generators & Proof Stats ---- *)

  fun mkCnf (numVars : int, clauses : int list list) : Sat.cnf =
    {numVars = numVars, clauses = Vector.fromList (List.map Vector.fromList clauses)}

  fun phpCnf (pigeons : int, holes : int) : Sat.cnf =
    let
      fun v (p, h) = p * holes + h + 1
      val atLeastOne =
        List.tabulate (pigeons, fn p =>
          List.tabulate (holes, fn h => v (p, h)))
      val atMostOne =
        List.concat
          (List.tabulate (holes, fn h =>
            List.concat
              (List.tabulate (pigeons, fn p1 =>
                List.tabulate (pigeons - p1 - 1, fn d =>
                  [~(v (p1, h)), ~(v (p1 + 1 + d, h))])))))
    in
      mkCnf (pigeons * holes, atLeastOne @ atMostOne)
    end

  fun nQueensClauses (n : int) : int * int list list =
    let
      fun qVar (r, c) = (r - 1) * n + c
      fun atMostOne [] = []
        | atMostOne (x :: xs) = List.map (fn y => [~x, ~y]) xs @ atMostOne xs
      fun rows r =
        if r > n then []
        else
          let val rv = List.tabulate (n, fn c => qVar (r, c + 1))
          in (rv :: atMostOne rv) @ rows (r + 1) end
      fun colsAll c =
        if c > n then []
        else atMostOne (List.tabulate (n, fn r => qVar (r + 1, c))) @ colsAll (c + 1)
      fun diag1 d =
        if d > n - 1 then []
        else
          let
            fun collect r =
              if r > n then []
              else
                let val c = r - d
                in if c >= 1 andalso c <= n then qVar (r, c) :: collect (r + 1)
                   else collect (r + 1)
                end
          in atMostOne (collect 1) @ diag1 (d + 1) end
      fun diag2 s =
        if s > 2 * n then []
        else
          let
            fun collect r =
              if r > n then []
              else
                let val c = s - r
                in if c >= 1 andalso c <= n then qVar (r, c) :: collect (r + 1)
                   else collect (r + 1)
                end
          in atMostOne (collect 1) @ diag2 (s + 1) end
    in
      (n * n, rows 1 @ colsAll 1 @ diag1 (~(n - 1)) @ diag2 2)
    end

  fun nQueensCnf (n : int) : Sat.cnf =
    let val (nv, cls) = nQueensClauses n in mkCnf (nv, cls) end

  (* Blocked N-Queens: force a queen at (1, 1), making 4-Queens UNSAT! *)
  fun blockedQueensCnf (n : int, extraUnitClauses : int list list) : Sat.cnf =
    let val (nv, cls) = nQueensClauses n
    in mkCnf (nv, cls @ extraUnitClauses) end

  (* Count exact (splits, conflicts) in an explicit DPLL refutation proof tree. *)
  fun dpllStats (pf : Sat.dpll_proof) : int * int =
    case pf of
      Sat.DpllConflict _ => (0, 1)
    | Sat.DpllUnit (_, _, sub) => dpllStats sub
    | Sat.DpllSplit (_, tBr, fBr) =>
        let
          val (s1, c1) = dpllStats tBr
          val (s2, c2) = dpllStats fBr
        in
          (1 + s1 + s2, c1 + c2)
        end

  (* Build canonical ROBDD for N-Queens using row-by-row conjunction for compact frontier. *)
  fun compileNQueensBdd (n : int) : {nodes : int, satCount : IntInf.int} =
    let
      val mgr = Bdd.createWithLimit {maxNodes = 250000}
      fun qVar (r, c) = Bdd.var (mgr, (r - 1) * n + c)
      fun andAll (xs : Bdd.node list) : Bdd.node =
        List.foldl (fn (b, acc) => Bdd.conj (mgr, acc, b)) (Bdd.one mgr) xs
      fun orAll (xs : Bdd.node list) : Bdd.node =
        List.foldl (fn (b, acc) => Bdd.disj (mgr, acc, b)) (Bdd.zero mgr) xs

      (* For each row r, exactly one column c has a queen; no earlier row r' < r attacks (r, c). *)
      fun rowFormula (r : int) : Bdd.node =
        orAll
          (List.tabulate (n, fn ci =>
             let
               val c = ci + 1
               val rowBits =
                 List.tabulate (n, fn cj =>
                   let val c2 = cj + 1
                   in if c2 = c then qVar (r, c2) else Bdd.neg (mgr, qVar (r, c2)) end)
               val attacks =
                 List.concat
                   (List.tabulate (r - 1, fn rPrev0 =>
                      let
                        val rPrev = rPrev0 + 1
                        val dr = r - rPrev
                        val cLeft = c - dr
                        val cRight = c + dr
                        val vCol = [Bdd.neg (mgr, qVar (rPrev, c))]
                        val vL = if cLeft >= 1 then [Bdd.neg (mgr, qVar (rPrev, cLeft))] else []
                        val vR = if cRight <= n then [Bdd.neg (mgr, qVar (rPrev, cRight))] else []
                      in
                        vCol @ vL @ vR
                      end))
             in
               andAll (rowBits @ attacks)
             end))

      val root =
        List.foldl
          (fn (r0, acc) => Bdd.conj (mgr, acc, rowFormula (r0 + 1)))
          (Bdd.one mgr)
          (List.tabulate (n, fn i => i))
      val cnt = Bdd.satCount (mgr, List.tabulate (n * n, fn i => i + 1), root)
      val () =
        if IntInf.> (cnt, IntInf.fromInt 0) then
          need (Option.isSome (Bdd.satOne (mgr, root)), "expected Bdd.satOne for satisfiable N-Queens")
        else
          need (not (Option.isSome (Bdd.satOne (mgr, root))), "expected NONE Bdd.satOne for UNSAT N-Queens")
    in
      {nodes = Bdd.nodeCount mgr, satCount = cnt}
    end

  (* ---- lib/draw Kripke Countermodel Panel Renderer ---- *)

  fun drawCenteredText (book : FontBook.t, typeface : FontBook.typeface_pair,
                        sizePt : real, cx : real, cy : real, col : Color.t, text : string) : Draw.node =
    let
      val para = FontLayout.layoutParagraph {
        book = book,
        typeface = typeface,
        sizePt = sizePt,
        maxWidthPt = NONE,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = FontLayout.AlignLeft,
        tabularNums = true
      } text
    in
      Draw.Paragraph {
        origin = G2.pt (cx - 0.5 * #widthPt para, cy - 0.5 * #heightPt para),
        paragraph = para,
        paint = Draw.Solid col
      }
    end

  fun arrowHead (tip : G2.point, dirX : real, dirY : real, len : real, halfW : real, col : Color.t) : Draw.node =
    let
      val bx = #x tip - dirX * len
      val by = #y tip - dirY * len
      val px = ~dirY * halfW
      val py = dirX * halfW
      val tri = P.polygon (Vector.fromList [
        tip,
        G2.pt (bx + px, by + py),
        G2.pt (bx - px, by - py)
      ])
    in
      Draw.Fill {contours = tri, rule = Draw.NonZero, paint = Draw.Solid col}
    end

  fun buildKripkePanel
        (book : FontBook.t,
         typeface : FontBook.typeface_pair,
         panelW : real,
         panelH : real,
         title : string,
         subtitle : string,
         model : Modal.kripke_model) : Draw.scene =
    let
      val cSlate = Color.fromRgb8 (30, 41, 59)
      val cMuted = Color.fromRgb8 (100, 116, 139)
      val cBorder = Color.fromRgb8 (203, 213, 225)
      val cCardBg = Color.fromRgb8 (250, 252, 255)
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cRootFill = Color.fromRgb8 (235, 245, 253)
      val cTrueFill = Color.fromRgb8 (236, 250, 245)
      val cFalseFill = Color.fromRgb8 (254, 242, 238)
      val cEdge = Color.fromRgb8 (51, 65, 85)
      val cLoop = Color.fromRgb8 (100, 116, 139)

      val worlds = #worlds model
      val rootW = #rootWorld model
      val rels = #relations model
      val vals = #valuation model
      val nW = List.length worlds

      fun pTrueAt (w : int) : bool =
        case List.find (fn (wid, _) => wid = w) vals of
          SOME (_, atoms) => List.exists (fn a => a = "p") atoms
        | NONE => false

      val nonSelfEdges =
        List.filter (fn (_, u, v) => u <> v) rels
      val rootOutEdges =
        List.filter (fn (_, u, _) => u = rootW) nonSelfEdges

      (* Deterministic clean layout tailored to the extracted Kripke graph shape. *)
      val worldPositions : (int * G2.point) list =
        if nW = 3 then
          let
            val others = List.filter (fn w => w <> rootW) worlds
            val w1 = List.nth (others, 0)
            val w2 = List.nth (others, 1)
          in
            if List.length rootOutEdges >= 2 then
              (* Branching 3-world countermodel (e.g. S4 refuting Axiom 5) *)
              [(rootW, G2.pt (108.0, 134.0)),
               (w1, G2.pt (296.0, 92.0)),
               (w2, G2.pt (296.0, 174.0))]
            else
              (* Chain 3-world countermodel (e.g. T refuting Axiom 4) *)
              [(rootW, G2.pt (86.0, 136.0)),
               (w1, G2.pt (222.0, 136.0)),
               (w2, G2.pt (358.0, 136.0))]
          end
        else if nW = 2 then
          let val other = List.hd (List.filter (fn w => w <> rootW) worlds)
          in [(rootW, G2.pt (130.0, 136.0)), (other, G2.pt (315.0, 136.0))] end
        else
          let
            val cx = 0.5 * panelW
            val cy = 136.0
            val rx = 115.0
            val ry = 54.0
          in
            List.tabulate (nW, fn i =>
              let
                val ang = ~Math.pi + 2.0 * Math.pi * Real.fromInt i / Real.fromInt (Int.max (1, nW))
              in
                (List.nth (worlds, i), G2.pt (cx + rx * Math.cos ang, cy + ry * Math.sin ang))
              end)
          end

      fun posOf (w : int) : G2.point =
        case List.find (fn (wid, _) => wid = w) worldPositions of
          SOME (_, pt) => pt
        | NONE => G2.pt (0.5 * panelW, 136.0)

      fun hasEdge (u : int, v : int) : bool =
        List.exists (fn (_, a, b) => a = u andalso b = v) rels

      val nodeR = 20.0
      val rootOuterR = 24.5

      fun radiusOf (w : int) : real = if w = rootW then rootOuterR else nodeR

      (* Render directed non-self accessibility edges with arrowheads *)
      fun renderEdge (_, u : int, v : int) : Draw.node =
        if u = v then Draw.Empty
        else
          let
            val pU = posOf u
            val pV = posOf v
            val dx = #x pV - #x pU
            val dy = #y pV - #y pU
            val dist = Math.sqrt (dx * dx + dy * dy)
          in
            if dist < 1.0 then Draw.Empty
            else
              let
                val ux = dx / dist
                val uy = dy / dist
                val rU = radiusOf u + 2.5
                val rV = radiusOf v + 3.0
                val bidir = hasEdge (v, u)
                val curveOff = if bidir then 14.0 else 0.0
                val nx = ~uy
                val ny = ux
                val startPt = G2.pt (#x pU + ux * rU + nx * (curveOff * 0.25),
                                     #y pU + uy * rU + ny * (curveOff * 0.25))
                val endPt = G2.pt (#x pV - ux * rV + nx * (curveOff * 0.25),
                                   #y pV - uy * rV + ny * (curveOff * 0.25))
                val midPt = G2.pt (0.5 * (#x pU + #x pV) + nx * curveOff,
                                   0.5 * (#y pU + #y pV) + ny * curveOff)
                val shaftEnd = G2.pt (#x endPt - ux * 5.0, #y endPt - uy * 5.0)
                val pathContours =
                  if bidir then
                    P.build (P.quadTo (midPt, shaftEnd) (P.moveTo startPt P.empty))
                  else
                    P.polyline (Vector.fromList [startPt, shaftEnd])
                val style : P.stroke_style = {
                  widthPt = 1.5, cap = P.CapRound, join = P.JoinRound,
                  dash = [], dashOffset = 0.0
                }
              in
                Draw.Group [
                  Draw.Stroke {contours = pathContours, style = style, paint = Draw.Solid cEdge},
                  arrowHead (endPt, ux, uy, 7.5, 3.6, cEdge)
                ]
              end
          end

      (* Render graceful reflexive self-loop on the outer side of each world node *)
      fun renderSelfLoop (_, u : int, v : int) : Draw.node =
        if u <> v then Draw.Empty
        else
          let
            val p = posOf u
            val r = radiusOf u
            val px = #x p
            val py = #y p
            val isBranch = (nW = 3 andalso List.length rootOutEdges >= 2)
            val (sPt, c1, c2, ePt, dirX, dirY) =
              if isBranch andalso u = rootW then
                (* Left loop for root world *)
                (G2.pt (px - r * 0.88, py - r * 0.45),
                 G2.pt (px - r - 28.0, py - 24.0),
                 G2.pt (px - r - 28.0, py + 24.0),
                 G2.pt (px - r * 0.90 - 1.5, py + r * 0.42),
                 0.82, ~0.57)
              else if isBranch then
                (* Right loop for branch targets w1, w2 *)
                (G2.pt (px + r * 0.88, py - r * 0.45),
                 G2.pt (px + r + 28.0, py - 24.0),
                 G2.pt (px + r + 28.0, py + 24.0),
                 G2.pt (px + r * 0.90 + 1.5, py + r * 0.42),
                 ~0.82, ~0.57)
              else
                (* Top loop for horizontal layouts *)
                (G2.pt (px - r * 0.45, py - r * 0.88),
                 G2.pt (px - 22.0, py - r - 25.0),
                 G2.pt (px + 22.0, py - r - 25.0),
                 G2.pt (px + r * 0.45, py - r * 0.90 - 1.5),
                 ~0.42, 0.90)
            val loopContours =
              P.build (P.cubicTo (c1, c2, ePt) (P.moveTo sPt P.empty))
            val style : P.stroke_style = {
              widthPt = 1.2, cap = P.CapRound, join = P.JoinRound,
              dash = [], dashOffset = 0.0
            }
          in
            Draw.Group [
              Draw.Stroke {contours = loopContours, style = style, paint = Draw.Solid cLoop},
              arrowHead (ePt, dirX, dirY, 5.8, 2.8, cLoop)
            ]
          end

      (* Render each world circle, label, root badge, and valuation pill *)
      fun renderWorld (w : int) : Draw.node =
        let
          val p = posOf w
          val px = #x p
          val py = #y p
          val isRoot = (w = rootW)
          val pVal = pTrueAt w
          val fillCol = if isRoot then cRootFill else if pVal then cTrueFill else cFalseFill
          val strokeCol = if isRoot then cBlue else if pVal then cGreen else cVerm
          val pillCol = if pVal then cGreen else cVerm
          val pillText = if pVal then "p = T" else "p = F"
          val wLabel = "w" ^ Int.toString w

          val outerRing =
            if isRoot then
              Draw.Stroke {
                contours = P.circle (p, rootOuterR),
                style = {widthPt = 1.5, cap = P.CapButt, join = P.JoinRound, dash = [], dashOffset = 0.0},
                paint = Draw.Solid cBlue
              }
            else Draw.Empty

          val innerCircle =
            Draw.FillAndStroke {
              contours = P.circle (p, nodeR),
              rule = Draw.NonZero,
              fill = Draw.Solid fillCol,
              style = {widthPt = 1.6, cap = P.CapButt, join = P.JoinRound, dash = [], dashOffset = 0.0},
              stroke = Draw.Solid strokeCol
            }

          val worldTxt = drawCenteredText (book, typeface, 9.5, px, py, cSlate, wLabel)

          (* Valuation pill positioned right below the world circle *)
          val pillW = 36.0
          val pillH = 14.0
          val pillY = py + radiusOf w + 5.0
          val pillBox : G2.box = {
            minX = px - 0.5 * pillW,
            minY = pillY,
            maxX = px + 0.5 * pillW,
            maxY = pillY + pillH
          }
          val valPill = Draw.Group [
            Draw.Fill {
              contours = P.roundedRect (pillBox, 4.0, 4.0),
              rule = Draw.NonZero,
              paint = Draw.Solid pillCol
            },
            drawCenteredText (book, typeface, 7.2, px, pillY + 0.5 * pillH, Color.white, pillText)
          ]

          val rootBadge =
            if isRoot then
              let
                val rbW = 30.0
                val rbH = 12.5
                val rbY = py - rootOuterR - rbH - 5.0
                val rbBox : G2.box = {
                  minX = px - 0.5 * rbW, minY = rbY,
                  maxX = px + 0.5 * rbW, maxY = rbY + rbH
                }
              in
                Draw.Group [
                  Draw.Fill {
                    contours = P.roundedRect (rbBox, 3.5, 3.5),
                    rule = Draw.NonZero,
                    paint = Draw.Solid cBlue
                  },
                  drawCenteredText (book, typeface, 6.8, px, rbY + 0.5 * rbH, Color.white, "root")
                ]
              end
            else Draw.Empty
        in
          Draw.Tagged {
            id = 500 + w,
            role = "kripke-world",
            child = Draw.Group [outerRing, innerCircle, worldTxt, valPill, rootBadge]
          }
        end

      val cardNode =
        Draw.FillAndStroke {
          contours = P.roundedRect ({minX = 6.0, minY = 44.0, maxX = panelW - 6.0, maxY = panelH - 12.0}, 8.0, 8.0),
          rule = Draw.NonZero,
          fill = Draw.Solid cCardBg,
          style = {widthPt = 0.9, cap = P.CapButt, join = P.JoinRound, dash = [], dashOffset = 0.0},
          stroke = Draw.Solid cBorder
        }

      val titleNode = drawCenteredText (book, typeface, 10.0, 0.5 * panelW, 14.0, cSlate, title)
      val subNode = drawCenteredText (book, typeface, 7.9, 0.5 * panelW, 29.5, cMuted, subtitle)
      val legendNode =
        drawCenteredText
          (book, typeface, 7.0, 0.5 * panelW, panelH - 22.0, cMuted,
           "Double ring: root w0  |  Loop: reflexive R  |  Arrow: accessibility R  |  Badge: valuation")
    in
      {
        widthPt = panelW,
        heightPt = panelH,
        background = SOME Color.white,
        root = Draw.Group (
          [titleNode, subNode, cardNode]
          @ List.map renderSelfLoop rels
          @ List.map renderEdge rels
          @ List.map renderWorld worlds
          @ [legendNode]
        )
      }
    end

  fun addSym (s, name, argSorts, resultSort) =
    Signature.addSymbol
      (s, {name = name, argSorts = argSorts, resultSort = resultSort, props = [], syntax = NONE})

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Propositional SAT: DPLL, CDCL (+ RUP Proof), and ROBDD          *)
      (* ================================================================== *)
      (* Satisfiable N-Queens checks (N = 4, 5, 6, 7) on both DPLL and CDCL *)
      fun checkSatBoth (n : int) : unit =
        let
          val cnf = nQueensCnf n
          val () =
            case Sat.solveDpll Sat.defaultBudget cnf of
              Sat.DpllSat m => need (Sat.verifyModel (cnf, m), "DPLL model invalid for " ^ Int.toString n ^ "-Queens")
            | _ => raise Fail ("DPLL failed to solve " ^ Int.toString n ^ "-Queens")
          val () =
            case Sat.solveCdcl Sat.defaultBudget cnf of
              Sat.CdclSat m => need (Sat.verifyModel (cnf, m), "CDCL model invalid for " ^ Int.toString n ^ "-Queens")
            | _ => raise Fail ("CDCL failed to solve " ^ Int.toString n ^ "-Queens")
        in () end
      val () = List.app checkSatBoth [4, 5, 6, 7]

      (* UNSAT benchmarks comparing DPLL proof tree vs CDCL RUP proof *)
      fun benchUnsat (label : string, cnf : Sat.cnf)
                     : {label : string, dpllSplits : int, dpllConflicts : int,
                        cdclLemmas : int, rupProof : Sat.rup_proof} =
        let
          val (splits, conflicts) =
            case Sat.solveDpll Sat.defaultBudget cnf of
              Sat.DpllUnsat dPf =>
                (need (Sat.verifyDpllProof (cnf, dPf), "DPLL refutation invalid on " ^ label);
                 dpllStats dPf)
            | _ => raise Fail ("DPLL expected UNSAT on " ^ label)
          val (lemmas, rupPf) =
            case Sat.solveCdcl Sat.defaultBudget cnf of
              Sat.CdclUnsat rPf =>
                (need (Sat.verifyRupProof (cnf, rPf), "CDCL RUP proof invalid on " ^ label);
                 (List.length (#lemmas rPf), rPf))
            | _ => raise Fail ("CDCL expected UNSAT on " ^ label)
        in
          {label = label, dpllSplits = splits, dpllConflicts = conflicts,
           cdclLemmas = lemmas, rupProof = rupPf}
        end

      val cnf3Q = nQueensCnf 3
      val cnfBlk4Q = blockedQueensCnf (4, [[1]])         (* Queen forced at (1,1): UNSAT *)
      val cnfPhp32 = phpCnf (3, 2)
      val cnfPhp43 = phpCnf (4, 3)
      val cnfPhp54 = phpCnf (5, 4)

      val u3Q = benchUnsat ("3-Queens", cnf3Q)
      val uBlk4Q = benchUnsat ("Blk 4-Q", cnfBlk4Q)
      val uPhp32 = benchUnsat ("PHP(3,2)", cnfPhp32)
      val uPhp43 = benchUnsat ("PHP(4,3)", cnfPhp43)
      val uPhp54 = benchUnsat ("PHP(5,4)", cnfPhp54)
      val php54RupLen = #cdclLemmas uPhp54

      (* Export self-contained Rocq .v proof for PHP(4,3) RUP refutation *)
      val rocqSatV =
        ProofExport.satRupToRocq {
          theoremName = "php_4_3_unsat_rup",
          cnf = cnfPhp43,
          proof = #rupProof uPhp43
        }
      val () = need (String.isSubstring "Theorem php_4_3_unsat_rup" rocqSatV
                     andalso String.isSubstring "Qed." rocqSatV
                     andalso not (String.isSubstring "Require" rocqSatV),
                     "satRupToRocq output check failed")

      (* ROBDD exact model counting & node scaling for N-Queens N = 3..7 *)
      val bddQ3 = compileNQueensBdd 3
      val bddQ4 = compileNQueensBdd 4
      val bddQ5 = compileNQueensBdd 5
      val bddQ6 = compileNQueensBdd 6
      val bddQ7 = compileNQueensBdd 7
      val () = need (IntInf.toInt (#satCount bddQ3) = 0
                     andalso IntInf.toInt (#satCount bddQ4) = 2
                     andalso IntInf.toInt (#satCount bddQ5) = 10
                     andalso IntInf.toInt (#satCount bddQ6) = 4
                     andalso IntInf.toInt (#satCount bddQ7) = 40,
                     "ROBDD N-Queens exact solution counts mismatch (expected 0, 2, 10, 4, 40)")

      (* Export a readable 4-variable ROBDD (majority/mux) to Graphviz DOT *)
      val dotBddMgr = Bdd.createWithLimit {maxNodes = 1024}
      val bv1 = Bdd.var (dotBddMgr, 1)
      val bv2 = Bdd.var (dotBddMgr, 2)
      val bv3 = Bdd.var (dotBddMgr, 3)
      val bv4 = Bdd.var (dotBddMgr, 4)
      val bddMuxRoot =
        Bdd.disj (dotBddMgr,
          Bdd.conj (dotBddMgr, bv1, Bdd.disj (dotBddMgr, bv2, bv3)),
          Bdd.conj (dotBddMgr, Bdd.neg (dotBddMgr, bv1),
                    Bdd.xor (dotBddMgr, bv3, bv4)))
      val bddDot =
        ProofExport.bddToDot (dotBddMgr, [(1, "sel"), (2, "a"), (3, "b"), (4, "c")], bddMuxRoot)
      val () = need (String.isSubstring "digraph robdd" bddDot
                     andalso String.isSubstring "label=\"sel\"" bddDot,
                     "bddToDot output check failed")

      (* ================================================================== *)
      (* 2. Modal Logics K, D, T, B, K4, S4, S5, K_n + Kripke Countermodel  *)
      (* ================================================================== *)
      val mp = Modal.MVar "p"
      val mq = Modal.MVar "q"
      fun mbox f = Modal.MBox ("", f)
      fun mdia f = Modal.MDiamond ("", f)
      fun mimpl (a, b) = Modal.MImpl (a, b)

      val axK = mimpl (mbox (mimpl (mp, mq)), mimpl (mbox mp, mbox mq))
      val axD = mimpl (mbox mp, mdia mp)
      val axT = mimpl (mbox mp, mp)
      val axB = mimpl (mp, mbox (mdia mp))
      val ax4 = mimpl (mbox mp, mbox (mbox mp))
      val ax5 = mimpl (mdia mp, mbox (mdia mp))

      val modalSystems = [
        ("K", Modal.SysK),
        ("D", Modal.SysD),
        ("T", Modal.SysT),
        ("B", Modal.SysB),
        ("K4", Modal.SysK4),
        ("S4", Modal.SysS4),
        ("S5", Modal.SysS5)
      ]
      val modalAxioms = [
        ("K", axK),
        ("D", axD),
        ("T", axT),
        ("B", axB),
        ("4", ax4),
        ("5", ax5)
      ]

      fun decideVerified (sys : Modal.logic_system, phi : Modal.formula) : bool =
        case Modal.decide Modal.defaultBudget (sys, phi) of
          Modal.Valid pf =>
            (need (Modal.verifyTableauProof (sys, phi, pf), "Modal tableau proof invalid");
             true)
        | Modal.Countermodel m =>
            (need (Modal.verifyFrame (sys, m) andalso Modal.verifyCountermodel (sys, phi, m),
                   "Modal countermodel verification failed");
             false)
        | Modal.BudgetExhausted msg => raise Fail ("Modal decision budget exhausted: " ^ msg)

      val validityGrid : bool list list =
        List.map (fn (_, sys) =>
          List.map (fn (_, phi) => decideVerified (sys, phi)) modalAxioms) modalSystems

      val validTotal =
        List.foldl (fn (row, acc) =>
          acc + List.foldl (fn (b, c) => if b then c + 1 else c) 0 row) 0 validityGrid
      (* Expected across 7 systems x 6 axioms: K(7)+D(5)+T(4)+B(2)+4(3)+5(1) = 22 valid, 20 countermodels *)
      val () = need (validTotal = 22, "Modal cube validity matrix total expected 22/42")

      (* Multi-modal K_n checks *)
      val mkValid =
        mimpl (Modal.MBox ("a", mimpl (mp, mq)),
               mimpl (Modal.MBox ("a", mp), Modal.MBox ("a", mq)))
      val mkInvalid = mimpl (Modal.MBox ("a", mp), Modal.MBox ("b", mp))
      val () = need (decideVerified (Modal.SysMultiK, mkValid)
                     andalso not (decideVerified (Modal.SysMultiK, mkInvalid)),
                     "Multi-modal K_n checks failed")

      (* Extract concrete 3-world Kripke countermodel refuting Axiom 5 (<>p -> []<>p) in S4 *)
      val s4Countermodel =
        case Modal.decide Modal.defaultBudget (Modal.SysS4, ax5) of
          Modal.Countermodel m =>
            (need (Modal.verifyFrame (Modal.SysS4, m)
                   andalso Modal.verifyCountermodel (Modal.SysS4, ax5, m)
                   andalso not (Modal.evalKripke (m, #rootWorld m, ax5)),
                   "S4 countermodel for Axiom 5 failed verification");
             m)
        | _ => raise Fail "expected finite Kripke countermodel refuting Axiom 5 in S4"

      val kripkeDot = ProofExport.kripkeModelToDot s4Countermodel
      val () = need (String.isSubstring "digraph kripke_model" kripkeDot
                     andalso String.isSubstring "doublecircle" kripkeDot,
                     "kripkeModelToDot output check failed")

      (* Cross-check Modal.standardTranslation + Fol.proveEntailment *)
      fun checkStFolValid (label : string, sys : Modal.logic_system, phi : Modal.formula) : unit =
        let
          val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (sys, phi)
          val cs = Fol.clausify (sign, frameAxioms @ [Fol.FNot translatedGoal])
        in
          case Fol.proveEntailment Fol.defaultBudget {
                 sign = sign, mode = Fol.OrderedResolution,
                 order = TermOrder.defaultKbo sign,
                 axioms = frameAxioms, goal = translatedGoal
               } of
            Fol.Refuted pf => need (Fol.verifyRefutation (cs, pf), "ST->FOL invalid proof: " ^ label)
          | _ => raise Fail ("ST->FOL failed to prove valid modal formula: " ^ label)
        end
      val () = checkStFolValid ("T: axT", Modal.SysT, axT)
      val () = checkStFolValid ("S4: ax4", Modal.SysS4, ax4)
      val () = checkStFolValid ("S5: ax5", Modal.SysS5, ax5)
      val () = checkStFolValid ("MultiK: axK_a", Modal.SysMultiK, mkValid)

      (* Invalid modal formula saturates under ST -> FOL *)
      val () =
        let
          val {sign, frameAxioms, translatedGoal} = Modal.standardTranslation (Modal.SysK, axT)
        in
          case Fol.proveEntailment Fol.defaultBudget {
                 sign = sign, mode = Fol.OrderedResolution,
                 order = TermOrder.defaultKbo sign,
                 axioms = frameAxioms, goal = translatedGoal
               } of
            Fol.Saturated _ => ()
          | _ => raise Fail "ST->FOL K: axT expected Saturated"
        end

      (* ================================================================== *)
      (* 3. First-Order Logic ATP: Superposition (Groups) & Pelletier       *)
      (* ================================================================== *)
      val (fg0, iSort) = Signature.addSort (Signature.empty, "i")
      val (fg1, oSort) = Signature.addSort (fg0, "o")
      val (fg2, eSym) = addSym (fg1, "e", [], iSort)
      val (fg3, invSym) = addSym (fg2, "inv", [iSort], iSort)
      val (fg4, mulSym) = addSym (fg3, "mul", [iSort, iSort], iSort)
      val (fg5, pSym) = addSym (fg4, "P", [iSort], oSort)
      val (fg6, qSym) = addSym (fg5, "Q", [iSort], oSort)
      val (fg7, rSym) = addSym (fg6, "R", [iSort], oSort)
      val (fg8, sSym) = addSym (fg7, "S", [iSort], oSort)
      val (fg9, fSym) = addSym (fg8, "F", [iSort], oSort)
      val (fg10, shSym) = addSym (fg9, "Shaves", [iSort, iSort], oSort)
      val (fg11, aSym) = addSym (fg10, "a", [], iSort)
      val (fg12, bSym) = addSym (fg11, "b", [], iSort)
      val (fg13, cSym) = addSym (fg12, "c", [], iSort)
      val (folSig, dSym) = addSym (fg13, "d", [], iSort)

      val vx = Term.mkVar ("x", iSort)
      val vy = Term.mkVar ("y", iSort)
      val vz = Term.mkVar ("z", iSort)
      val tx = Term.Var vx
      val ty = Term.Var vy
      val tz = Term.Var vz
      val te = Term.mkConst eSym
      val ta = Term.mkConst aSym
      val tb = Term.mkConst bSym
      val tc = Term.mkConst cSym
      val td = Term.mkConst dSym
      fun finv t = Term.App (invSym, [t])
      fun fmul (u, v) = Term.App (mulSym, [u, v])
      fun feq (u, v) = Fol.FAtom (Fol.Eq (u, v))
      fun fP t = Fol.FAtom (Fol.Pred (pSym, [t]))
      fun fQ t = Fol.FAtom (Fol.Pred (qSym, [t]))
      fun fR t = Fol.FAtom (Fol.Pred (rSym, [t]))
      fun fS t = Fol.FAtom (Fol.Pred (sSym, [t]))
      fun fF t = Fol.FAtom (Fol.Pred (fSym, [t]))
      fun fSh (u, v) = Fol.FAtom (Fol.Pred (shSym, [u, v]))

      val folKbo = TermOrder.defaultKbo folSig

      fun proveFolVerified (label : string, sig0 : Signature.t, mode : Fol.prover_mode,
                            axioms : Fol.formula list, goal : Fol.formula) : Fol.refutation_proof =
        let
          val cs = Fol.clausify (sig0, axioms @ [Fol.FNot goal])
        in
          case Fol.proveEntailment Fol.defaultBudget {
                 sign = sig0, mode = mode, order = TermOrder.defaultKbo sig0,
                 axioms = axioms, goal = goal
               } of
            Fol.Refuted pf =>
              (need (Fol.verifyRefutation (cs, pf), "FOL refutation verification failed: " ^ label);
               pf)
          | _ => raise Fail ("FOL prover failed on " ^ label)
        end

      val groupFolAxioms = [
        Fol.FForall (vx, feq (fmul (te, tx), tx)),
        Fol.FForall (vx, feq (fmul (finv tx, tx), te)),
        Fol.FForall (vx, Fol.FForall (vy, Fol.FForall (vz, feq (fmul (fmul (tx, ty), tz), fmul (tx, fmul (ty, tz))))))
      ]
      val pfGrpRightInv =
        proveFolVerified ("Group right-inverse", folSig, Fol.Superposition,
                          groupFolAxioms, Fol.FForall (vx, feq (fmul (tx, finv tx), te)))
      val pfGrpRightId =
        proveFolVerified ("Group right-identity", folSig, Fol.Superposition,
                          groupFolAxioms, Fol.FForall (vx, feq (fmul (tx, te), tx)))
      val pfGrpDoubleInv =
        proveFolVerified ("Group double-inverse", folSig, Fol.Superposition,
                          groupFolAxioms, Fol.FForall (vx, feq (finv (finv tx), tx)))
      val pfGrpExp2Abelian =
        proveFolVerified ("Exp-2 group is Abelian", folSig, Fol.Superposition,
                          groupFolAxioms @ [Fol.FForall (vx, feq (fmul (tx, tx), te))],
                          Fol.FForall (vx, Fol.FForall (vy, feq (fmul (tx, ty), fmul (ty, tx)))))

      (* Pelletier 18, 24, Barber, 34 (Andrews), 47 (Schubert Steamroller via TPTP), 48 *)
      val pel18 = Fol.FExists (vy, Fol.FForall (vx, Fol.FImpl (fF ty, fF tx)))
      val pfPel18 = proveFolVerified ("Pelletier 18", folSig, Fol.OrderedResolution, [], pel18)

      val pel24Axioms = [
        Fol.FNot (Fol.FExists (vx, Fol.FAnd (fS tx, fQ tx))),
        Fol.FForall (vx, Fol.FImpl (fP tx, Fol.FOr (fQ tx, fR tx))),
        Fol.FImpl (Fol.FNot (Fol.FExists (vx, fP tx)), Fol.FExists (vx, fQ tx)),
        Fol.FForall (vx, Fol.FImpl (Fol.FOr (fQ tx, fR tx), fS tx))
      ]
      val pfPel24 =
        proveFolVerified ("Pelletier 24", folSig, Fol.OrderedResolution,
                          pel24Axioms, Fol.FExists (vx, Fol.FAnd (fP tx, fR tx)))

      val barber =
        Fol.FNot (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (fSh (tx, ty), Fol.FNot (fSh (ty, ty))))))
      val pfBarber = proveFolVerified ("Barber paradox", folSig, Fol.OrderedResolution, [], barber)

      val lhs34 =
        Fol.FIff
          (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (fP tx, fP ty))),
           Fol.FIff (Fol.FExists (vx, fQ tx), Fol.FForall (vy, fQ ty)))
      val rhs34 =
        Fol.FIff
          (Fol.FExists (vx, Fol.FForall (vy, Fol.FIff (fQ tx, fQ ty))),
           Fol.FIff (Fol.FExists (vx, fP tx), Fol.FForall (vy, fP ty)))
      val pfPel34 =
        proveFolVerified ("Pelletier 34 (Andrews)", folSig, Fol.OrderedResolution,
                          [], Fol.FIff (lhs34, rhs34))

      val pel48 =
        Fol.FImpl
          (Fol.FAnd (Fol.FOr (feq (ta, tb), feq (tc, td)),
                     Fol.FOr (feq (ta, tc), feq (tb, td))),
           Fol.FOr (feq (ta, td), feq (tb, tc)))
      val pfPel48 = proveFolVerified ("Pelletier 48", folSig, Fol.Superposition, [], pel48)

      val steamrollerTptp =
        "fof(a1, axiom, ![X]: (wolf(X) => animal(X))).\n"
        ^ "fof(a2, axiom, ![X]: (fox(X) => animal(X))).\n"
        ^ "fof(a3, axiom, ![X]: (bird(X) => animal(X))).\n"
        ^ "fof(a4, axiom, ![X]: (caterpillar(X) => animal(X))).\n"
        ^ "fof(a5, axiom, ![X]: (snail(X) => animal(X))).\n"
        ^ "fof(a6, axiom, ?[X]: wolf(X)).\n"
        ^ "fof(a7, axiom, ?[X]: fox(X)).\n"
        ^ "fof(a8, axiom, ?[X]: bird(X)).\n"
        ^ "fof(a9, axiom, ?[X]: caterpillar(X)).\n"
        ^ "fof(a10, axiom, ?[X]: snail(X)).\n"
        ^ "fof(a11, axiom, ?[X]: grain(X)).\n"
        ^ "fof(a12, axiom, ![X]: (grain(X) => plant(X))).\n"
        ^ "fof(a13, axiom, ![X]: (animal(X) => ((![Y]: (plant(Y) => eats(X, Y))) | (![Y]: ((animal(Y) & smaller(Y, X) & (?[Z]: (plant(Z) & eats(Y, Z)))) => eats(X, Y)))))).\n"
        ^ "fof(a14, axiom, ![X, Y]: ((caterpillar(X) & bird(Y)) => smaller(X, Y))).\n"
        ^ "fof(a15, axiom, ![X, Y]: ((snail(X) & bird(Y)) => smaller(X, Y))).\n"
        ^ "fof(a16, axiom, ![X, Y]: ((bird(X) & fox(Y)) => smaller(X, Y))).\n"
        ^ "fof(a17, axiom, ![X, Y]: ((fox(X) & wolf(Y)) => smaller(X, Y))).\n"
        ^ "fof(a18, axiom, ![X, Y]: ((wolf(X) & fox(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a19, axiom, ![X, Y]: ((wolf(X) & grain(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a20, axiom, ![X, Y]: ((bird(X) & caterpillar(Y)) => eats(X, Y))).\n"
        ^ "fof(a21, axiom, ![X, Y]: ((bird(X) & snail(Y)) => ~eats(X, Y))).\n"
        ^ "fof(a22, axiom, ![X]: (caterpillar(X) => (?[Y]: (plant(Y) & eats(X, Y))))).\n"
        ^ "fof(a23, axiom, ![X]: (snail(X) => (?[Y]: (plant(Y) & eats(X, Y))))).\n"
        ^ "fof(goal, conjecture, ?[X, Y]: (animal(X) & animal(Y) & (?[Z]: (grain(Z) & eats(Y, Z) & eats(X, Y))))).\n"
      val srParsed = Fol.parseTptp steamrollerTptp
      val srGoal = case #conjecture srParsed of SOME (_, g) => g | NONE => raise Fail "missing steamroller goal"
      val pfSteamroller =
        proveFolVerified ("Pelletier 47 (Steamroller)", #sign srParsed, Fol.OrderedResolution,
                          List.map #2 (#axioms srParsed), srGoal)

      val folDot = ProofExport.folProofToDot (folSig, pfGrpRightInv)
      val () = need (String.isSubstring "digraph fol_refutation" folDot
                     andalso String.isSubstring "[]" folDot
                     andalso String.isSubstring "doubleoctagon" folDot,
                     "folProofToDot output check failed")
      val _ = (folKbo, pfGrpRightId, pfGrpDoubleInv, pfGrpExp2Abelian,
               pfPel18, pfPel24, pfBarber, pfPel34, pfPel48)

      (* ================================================================== *)
      (* 4. Compose Combined lib/draw + lib/plot 2x2 Publication Figure     *)
      (* ================================================================== *)
      val (book, hasLm) = loadPublicationBook ()
      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cPurple = Vector.sub (ColorPalette.okabeIto, 6)
      val cSky = Vector.sub (ColorPalette.okabeIto, 1)
      val crispPalette = Vector.fromList [cBlue, cOrange, cGreen, cVerm, cPurple, cSky]

      val panelW = 445.0
      val panelH = 252.0
      val gapPt = 16.0
      val baseTheme = PlotTheme.publication
      val base0 = #base baseTheme
      val customBase : VizTheme.t = {
        name = #name base0,
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = 10.0,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = crispPalette,
        colormap = #colormap base0,
        divergingColormap = #divergingColormap base0
      }
      val theme : PlotTheme.t = {
        base = customBase,
        widthPt = panelW,
        heightPt = panelH,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.4,
        tickLabelSizePt = 7.4,
        legendSizePt = 7.2,
        lineWidthPt = 1.5
      }

      (* Panel 1 (top-left): Native lib/draw Kripke Countermodel Diagram *)
      val panel1Scene =
        buildKripkePanel
          (book, #typeface (#base theme), panelW, panelH,
           "Kripke Countermodel (S4 Refutes Axiom 5)",
           "Formula: <>p -> []<>p  |  verifyFrame(S4)=true, eval(w0)=false",
           s4Countermodel)

      (* Panel 2 (top-right): SAT UNSAT Proof Size (DPLL vs CDCL RUP) *)
      val satGroups = [
        ("3-Q", [("DPLL Splits", Real.fromInt (#dpllSplits u3Q)),
                 ("DPLL Confl.", Real.fromInt (#dpllConflicts u3Q)),
                 ("CDCL RUP", Real.fromInt (#cdclLemmas u3Q))]),
        ("Blk 4-Q", [("DPLL Splits", Real.fromInt (#dpllSplits uBlk4Q)),
                     ("DPLL Confl.", Real.fromInt (#dpllConflicts uBlk4Q)),
                     ("CDCL RUP", Real.fromInt (#cdclLemmas uBlk4Q))]),
        ("PHP(3,2)", [("DPLL Splits", Real.fromInt (#dpllSplits uPhp32)),
                      ("DPLL Confl.", Real.fromInt (#dpllConflicts uPhp32)),
                      ("CDCL RUP", Real.fromInt (#cdclLemmas uPhp32))]),
        ("PHP(4,3)", [("DPLL Splits", Real.fromInt (#dpllSplits uPhp43)),
                      ("DPLL Confl.", Real.fromInt (#dpllConflicts uPhp43)),
                      ("CDCL RUP", Real.fromInt (#cdclLemmas uPhp43))]),
        ("PHP(5,4)", [("DPLL Splits", Real.fromInt (#dpllSplits uPhp54)),
                      ("DPLL Confl.", Real.fromInt (#dpllConflicts uPhp54)),
                      ("CDCL RUP", Real.fromInt (#cdclLemmas uPhp54))])
      ]
      val maxSatY =
        List.foldl (fn ((_, ps), m) =>
          List.foldl (fn ((_, v), m2) => Real.max (m2, v)) m ps) 10.0 satGroups
      val panel2Plot =
        Plot.withTheme theme (
          Plot.withTitle "SAT UNSAT Proof Effort (DPLL vs. CDCL)" (
            Plot.withSubtitle "Verified DPLL splits/conflicts vs. CDCL RUP lemmas" (
              Plot.withXLabel "UNSAT Benchmark" (
                Plot.withYLabel "Proof Count" (
                  Plot.withYLim (0.0, maxSatY * 1.18) (
                    Plot.withLegend Plot.LegendOutsideRight (
                      Plot.plot2d [Plot.groupedBar satGroups])))))))
      val panel2Scene = #scene (Plot.compile book (Plot.single panel2Plot))

      (* Panel 3 (bottom-left): ROBDD Node Scaling & Exact Model Counts *)
      val bddPts = Vector.fromList [
        (3.0, Real.fromInt (#nodes bddQ3)),
        (4.0, Real.fromInt (#nodes bddQ4)),
        (5.0, Real.fromInt (#nodes bddQ5)),
        (6.0, Real.fromInt (#nodes bddQ6)),
        (7.0, Real.fromInt (#nodes bddQ7))
      ]
      val maxBddY = Real.fromInt (#nodes bddQ7)
      val yOff = maxBddY * 0.085
      val panel3Plot =
        Plot.withTheme theme (
          Plot.withTitle "ROBDD Node Scaling (N-Queens)" (
            Plot.withSubtitle "Hash-consed canonical ROBDD size & exact satCount" (
              Plot.withXLabel "Board Size N" (
                Plot.withYLabel "Unique ROBDD Nodes" (
                  Plot.withXLim (2.6, 7.5) (
                    Plot.withYLim (0.0, maxBddY * 1.24) (
                      Plot.withXTicks (SOME [
                        {value = 3.0, label = "3", major = true},
                        {value = 4.0, label = "4", major = true},
                        {value = 5.0, label = "5", major = true},
                        {value = 6.0, label = "6", major = true},
                        {value = 7.0, label = "7", major = true}
                      ]) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "ROBDD Nodes" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.9 (Plot.line bddPts))),
                            Plot.withLabel "N-Queens" (
                              Plot.withColor cVerm (Plot.withMarker (Plot.MarkerCircle, 3.8) (Plot.scatter bddPts))),
                            Plot.textAnnot {x = 2.95, y = Real.fromInt (#nodes bddQ3) + yOff, text = "sat=0"},
                            Plot.textAnnot {x = 3.92, y = Real.fromInt (#nodes bddQ4) + yOff, text = "sat=2"},
                            Plot.textAnnot {x = 4.65, y = Real.fromInt (#nodes bddQ5) + yOff * 1.15, text = "sat=10"},
                            Plot.textAnnot {x = 5.52, y = Real.fromInt (#nodes bddQ6) + yOff * 1.15, text = "sat=4"},
                            Plot.textAnnot {x = 6.42, y = Real.fromInt (#nodes bddQ7) + yOff * 0.70, text = "sat=40"}
                          ])))))))))
      val panel3Scene = #scene (Plot.compile book (Plot.single panel3Plot))

      (* Panel 4 (bottom-right): Modal Cube Validity Matrix (7 Systems x 6 Axioms) *)
      val xAxiomLabels = Vector.fromList ["K", "D", "T", "B", "4", "5"]
      val sysNames = List.map #1 modalSystems
      val nSys = List.length sysNames
      val revYLabels = Vector.tabulate (nSys, fn r => List.nth (sysNames, nSys - 1 - r))
      val heatMat =
        Vector.tabulate (nSys, fn r =>
          let val srcRow = List.nth (validityGrid, nSys - 1 - r)
          in Vector.fromList (List.map (fn b => if b then 1.0 else 0.0) srcRow) end)
      val modalCmap = [
        (0.0, Color.fromRgb8 (242, 206, 192)),
        (1.0, cBlue)
      ]
      val panel4Plot =
        Plot.withTheme theme (
          Plot.withTitle "Modal Cube Validity Matrix (K .. S5)" (
            Plot.withSubtitle "1 = Verified Tableau Proof  |  0 = Verified Kripke Countermodel" (
              Plot.withXLabel "Characteristic Axiom" (
                Plot.withYLabel "Modal System" (
                  Plot.withLegend Plot.LegendNone (
                    Plot.plot2d [
                      Plot.withColormap modalCmap (
                        Plot.heatmap {
                          xLabels = xAxiomLabels,
                          yLabels = revYLabels,
                          annotate = true
                        } heatMat)
                    ]))))))
      val panel4Scene = #scene (Plot.compile book (Plot.single panel4Plot))

      (* Compose all 4 panels into one unified 2x2 master Draw.scene *)
      val masterW = 2.0 * panelW + gapPt
      val masterH = 2.0 * panelH + gapPt
      val drawScene : Draw.scene = {
        widthPt = masterW,
        heightPt = masterH,
        background = SOME Color.white,
        root = Draw.Group [
          #root panel1Scene,
          Draw.translate (panelW + gapPt, 0.0) (#root panel2Scene),
          Draw.translate (0.0, panelH + gapPt) (#root panel3Scene),
          Draw.translate (panelW + gapPt, panelH + gapPt) (#root panel4Scene)
        ]
      }

      (* ---- Validate PNG (signature + Png.decode + luma variance), SVG 2, PDF 2.0 ---- *)
      val rasterOpts : DrawRaster.options = {
        dpi = 84.0,
        tolerancePx = 0.20,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterImg = DrawRaster.rasterize rasterOpts drawScene
      val pngBytes = Png.encode rasterImg
      val () = need (hasBytesPrefix (pngBytes, [0w137, 0w80, 0w78, 0w71, 0w13, 0w10, 0w26, 0w10]),
                     "invalid PNG magic signature")
      val pngHdr = Png.inspectHeader pngBytes
      val decodedImg = Png.decode pngBytes
      val imgW = Image.width decodedImg
      val imgH = Image.height decodedImg
      val lumaVar = imageLumaVariance decodedImg
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH
                     andalso imgW > 800 andalso imgH > 500
                     andalso lumaVar > 50.0,
                     "PNG decode dimensions or non-blank pixel variance check failed")

      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Logic: SAT, Modal Kripke Countermodels & FOL Theorem Proving",
        author = SOME "Rune Logic Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0
                     andalso Pdf.pageCount pdfDoc = 1
                     andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                     andalso List.null pdfDiags,
                     "PDF 2.0 validation failed")

      val (pngSz, svgSz, pdfSz, rocqSz, folDotSz, kripkeDotSz, bddDotSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "sat_modal_and_fol_prover.png")
            val pSvg = OS.Path.concat (dir, "sat_modal_and_fol_prover.svg")
            val pPdf = OS.Path.concat (dir, "sat_modal_and_fol_prover.pdf")
            val pRocq = OS.Path.concat (dir, "sat_rup_refutation.v")
            val pFolDot = OS.Path.concat (dir, "fol_refutation.dot")
            val pKripkeDot = OS.Path.concat (dir, "kripke_model.dot")
            val pBddDot = OS.Path.concat (dir, "bdd.dot")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val () = writeText (pRocq, rocqSatV)
            val () = writeText (pFolDot, folDot)
            val () = writeText (pKripkeDot, kripkeDot)
            val () = writeText (pBddDot, bddDot)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val s4 = Position.toInt (OS.FileSys.fileSize pRocq)
            val s5 = Position.toInt (OS.FileSys.fileSize pFolDot)
            val s6 = Position.toInt (OS.FileSys.fileSize pKripkeDot)
            val s7 = Position.toInt (OS.FileSys.fileSize pBddDot)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes
                           andalso s4 = String.size rocqSatV
                           andalso s5 = String.size folDot
                           andalso s6 = String.size kripkeDot
                           andalso s7 = String.size bddDot,
                           "output artifact size mismatch")
          in (s1, s2, s3, s4, s5, s6, s7) end)
    in
      print "Logic Example 3: SAT (DPLL/CDCL/ROBDD), Modal Kripke & FOL Prover\n";
      print ("  sat: nQueens(4..7)=SAT(both) PHP(4,3)=(dpllConfl=" ^ Int.toString (#dpllConflicts uPhp43)
             ^ ",cdclRup=" ^ Int.toString (#cdclLemmas uPhp43) ^ ")"
             ^ " PHP(5,4)=(cdclRup=" ^ Int.toString php54RupLen ^ ",verified=true)\n");
      print ("  robdd: Q4=(nodes=" ^ Int.toString (#nodes bddQ4) ^ ",sat=" ^ IntInf.toString (#satCount bddQ4) ^ ")"
             ^ " Q5=(nodes=" ^ Int.toString (#nodes bddQ5) ^ ",sat=" ^ IntInf.toString (#satCount bddQ5) ^ ")"
             ^ " Q6=(nodes=" ^ Int.toString (#nodes bddQ6) ^ ",sat=" ^ IntInf.toString (#satCount bddQ6) ^ ")"
             ^ " Q7=(nodes=" ^ Int.toString (#nodes bddQ7) ^ ",sat=" ^ IntInf.toString (#satCount bddQ7) ^ ")\n");
      print ("  modal: cube=42(valid=" ^ Int.toString validTotal ^ ",cm=" ^ Int.toString (42 - validTotal) ^ ")"
             ^ " multiK=ok stFolCrossCheck=5/5"
             ^ " s4Ax5Countermodel=(worlds=" ^ Int.toString (List.length (#worlds s4Countermodel))
             ^ ",edges=" ^ Int.toString (List.length (#relations s4Countermodel)) ^ ")\n");
      print ("  fol: superposition=(4 group lemmas + Pel48, rightInvSteps="
             ^ Int.toString (Vector.length (#steps pfGrpRightInv)) ^ ")"
             ^ " orderedRes=(Pel18,Pel24,Barber,Pel34,Steamroller="
             ^ Int.toString (Vector.length (#steps pfSteamroller)) ^ "steps,allVerified=true)\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm
             ^ " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")"
             ^ " svg2=" ^ Int.toString svgSz ^ "B(diags=0)"
             ^ " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)"
             ^ " rocq=" ^ Int.toString rocqSz ^ "B dots=("
             ^ Int.toString folDotSz ^ "," ^ Int.toString kripkeDotSz ^ "," ^ Int.toString bddDotSz ^ ")B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (sat_modal_and_fol_prover.{png,svg,pdf}, sat_rup_refutation.v, fol_refutation.dot, kripke_model.dot, bdd.dot)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: sat_modal_and_fol_prover [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = SatModalAndFolProverExample.main ()
