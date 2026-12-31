(* 3D mathematical plotting helpers: bounding box normalization, 3D axes with
   back-face gridlines and billboarded LaTeX math labels, surface/parametric/
   complex-Riemann meshes with floor contours, 3D curves, scatter, quiver,
   and 3D ODE attractors lowered to Draw3d.scene3d (docs/plans/lib/plot.md, M13). *)

structure Plot3dHelper =
struct
  structure G2 = Geom2d
  structure G3 = Geom3d

  val maxGrid3d : int = 96
  val maxQuiver3d : int = 12
  val nan : real = 0.0 / 0.0

  fun clampGrid3d (n : int) : int = Int.max (2, Int.min (maxGrid3d, n))

  fun isFinitePt3 ({x, y, z} : G3.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun lerpSafe (a : real, b : real, t : real) : real =
    let val d = b - a
    in
      if Real.isFinite d then a + t * d
      else (1.0 - t) * a + t * b
    end

  fun padBox3 (b : G3.box3) : G3.box3 =
    let
      fun fixAxis (lo0, hi0) =
        if not (Real.isFinite lo0) orelse not (Real.isFinite hi0) then (~1.0, 1.0)
        else
          let
            val (lo, hi) = if lo0 <= hi0 then (lo0, hi0) else (hi0, lo0)
            val halfSpan = 0.5 * hi - 0.5 * lo
          in
            if halfSpan <= 0.0 then
              let
                val av = Real.abs lo
                val d =
                  if Real.== (av, 0.0) then 1.0
                  else if av >= 1.0e~9 then Real.max (1.0, av * 0.1)
                  else av * 0.1
                val lo1 = if Real.isFinite (lo - d) then lo - d else lo
                val hi1 = if Real.isFinite (hi + d) then hi + d else hi
              in
                if hi1 > lo1 then (lo1, hi1)
                else if lo > 0.0 then (lo * 0.9, lo)
                else (lo, lo * 0.9)
              end
            else (lo, hi)
          end
      val (x0, x1) = fixAxis (#minX b, #maxX b)
      val (y0, y1) = fixAxis (#minY b, #maxY b)
      val (z0, z1) = fixAxis (#minZ b, #maxZ b)
    in
      {minX = x0, maxX = x1, minY = y0, maxY = y1, minZ = z0, maxZ = z1}
    end

  fun normAxis (lo : real, hi : real, v : real) : real =
    let
      val span = hi - lo
    in
      if Real.isFinite span andalso span > 0.0 then
        let val d = v - lo
        in
          if Real.isFinite d then ~1.0 + 2.0 * (d / span)
          else ~1.0 + 2.0 * ((0.5 * v - 0.5 * lo) / (0.5 * span))
        end
      else
        let val hSpan = 0.5 * hi - 0.5 * lo
        in
          if Real.isFinite hSpan andalso hSpan > 0.0 then
            ~1.0 + 2.0 * ((0.5 * v - 0.5 * lo) / hSpan)
          else 0.0
        end
    end

  fun normAxisVec (lo : real, hi : real, dv : real) : real =
    let
      val span = hi - lo
    in
      if Real.isFinite span andalso span > 0.0 then 2.0 * (dv / span)
      else
        let val hSpan = 0.5 * hi - 0.5 * lo
        in if Real.isFinite hSpan andalso hSpan > 0.0 then dv / hSpan else 0.0 end
    end

  (* Map data-space box3 into normalized [-1, 1]^3 cube for uniform camera framing. *)
  fun normPt (b : G3.box3) ({x, y, z} : G3.point3) : G3.point3 =
    G3.pt3 (
      normAxis (#minX b, #maxX b, x),
      normAxis (#minY b, #maxY b, y),
      normAxis (#minZ b, #maxZ b, z)
    )

  fun normVec (b : G3.box3) ({dx, dy, dz} : G3.vec3) : G3.vec3 =
    G3.vec3 (
      normAxisVec (#minX b, #maxX b, dx),
      normAxisVec (#minY b, #maxY b, dy),
      normAxisVec (#minZ b, #maxZ b, dz)
    )

  val maxTextBytes3d : int = 4096

  fun capText3d (s : string) : string =
    let val n = String.size s
    in
      if n <= maxTextBytes3d then s
      else
        let
          fun back i =
            if i <= 0 then 0
            else
              let val b = Char.ord (String.sub (s, i))
              in if b >= 128 andalso b < 192 then back (i - 1) else i end
        in String.substring (s, 0, back maxTextBytes3d) end
    end

  fun layoutMathNode (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                      color : Color.t, text : string) : Draw.node * real * real =
    let
      val para = VizText.layoutText {
        book = book,
        theme = #base theme,
        sizePt = sizePt,
        maxWidthPt = NONE,
        align = FontLayout.AlignLeft,
        tabularNums = true
      } (capText3d text)
      val w = #widthPt para
      val h = #heightPt para
      val node = Draw.Paragraph {
        origin = G2.pt (~0.5 * w, ~0.5 * h),
        paragraph = para,
        paint = Draw.Solid color
      }
    in
      (node, w, h)
    end

  (* Build 3D bounding cube back walls, gridlines, ticks, and billboarded axis labels. *)
  fun buildAxes3d {
        book : FontBook.t,
        theme : PlotTheme.t,
        dataBox : G3.box3,
        camera : G3.camera,
        xLabel : string,
        yLabel : string,
        zLabel : string
      } : Draw3d.node3d =
    let
      val eye = #eye camera
      val backX = if #x eye >= 0.0 then ~1.0 else 1.0
      val backY = if #y eye >= 0.0 then ~1.0 else 1.0
      val backZ = if #z eye >= 0.0 then ~1.0 else 1.0
      val frontX = ~backX
      val frontY = ~backY
      val frontZ = ~backZ

      val fg = #foreground (#base theme)
      val gridCol = #gridColor theme
      val wallCol =
        if Color.luminance (#panelBackground theme) < 0.2 then
          Color.withAlpha 0.85 (#panelBackground theme)
        else
          Color.withAlpha 0.72 (ColorPalette.mix ColorPalette.InterpSrgb 0.06 (#panelBackground theme, fg))

      (* Three back walls *)
      val wallXY = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, ~1.0, backZ), G3.pt3 (1.0, ~1.0, backZ),
          G3.pt3 (1.0, 1.0, backZ), G3.pt3 (~1.0, 1.0, backZ)
        ],
        fill = wallCol,
        stroke = SOME (Color.withAlpha 0.45 fg, 0.6),
        shading = Draw3d.Unlit,
        opacity = 1.0
      }
      val wallXZ = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (~1.0, backY, ~1.0), G3.pt3 (1.0, backY, ~1.0),
          G3.pt3 (1.0, backY, 1.0), G3.pt3 (~1.0, backY, 1.0)
        ],
        fill = wallCol,
        stroke = SOME (Color.withAlpha 0.45 fg, 0.6),
        shading = Draw3d.Unlit,
        opacity = 1.0
      }
      val wallYZ = Draw3d.Polygon3d {
        vertices = Vector.fromList [
          G3.pt3 (backX, ~1.0, ~1.0), G3.pt3 (backX, 1.0, ~1.0),
          G3.pt3 (backX, 1.0, 1.0), G3.pt3 (backX, ~1.0, 1.0)
        ],
        fill = wallCol,
        stroke = SOME (Color.withAlpha 0.45 fg, 0.6),
        shading = Draw3d.Unlit,
        opacity = 1.0
      }

      fun seg3 (a, b, col, w) =
        Draw3d.Polyline3d {points = Vector.fromList [a, b], color = col, widthPt = w, dash = []}

      val xTicks = List.filter #major (VizScale.ticks {
        scale = VizScale.Linear, minVal = #minX dataBox, maxVal = #maxX dataBox,
        targetCount = 5, availablePt = 180.0, labelSizePt = #tickLabelSizePt theme
      })
      val yTicks = List.filter #major (VizScale.ticks {
        scale = VizScale.Linear, minVal = #minY dataBox, maxVal = #maxY dataBox,
        targetCount = 5, availablePt = 180.0, labelSizePt = #tickLabelSizePt theme
      })
      val zTicks = List.filter #major (VizScale.ticks {
        scale = VizScale.Linear, minVal = #minZ dataBox, maxVal = #maxZ dataBox,
        targetCount = 5, availablePt = 160.0, labelSizePt = #tickLabelSizePt theme
      })

      val xGridAndTicks =
        List.concat (List.map (fn tk =>
          let val u = normAxis (#minX dataBox, #maxX dataBox, #value tk)
          in
            if not (Real.isFinite u) orelse u < ~1.001 orelse u > 1.001 then []
            else
              let
                val (lblNode, _, _) = layoutMathNode (book, theme, #tickLabelSizePt theme, fg, #label tk)
                val gridLines =
                  if #showMajorGrid theme then
                    [seg3 (G3.pt3 (u, ~1.0, backZ), G3.pt3 (u, 1.0, backZ), gridCol, 0.5),
                     seg3 (G3.pt3 (u, backY, ~1.0), G3.pt3 (u, backY, 1.0), gridCol, 0.5)]
                  else []
                val tickMark = seg3 (G3.pt3 (u, frontY, backZ), G3.pt3 (u, frontY * 1.05, backZ), fg, 0.7)
                val tickLbl = Draw3d.Billboard3d {
                  anchor = G3.pt3 (u, frontY * 1.14, backZ),
                  offsetPt = G2.vec (0.0, 4.0),
                  node = lblNode
                }
              in
                gridLines @ [tickMark, tickLbl]
              end
          end) xTicks)

      val yGridAndTicks =
        List.concat (List.map (fn tk =>
          let val u = normAxis (#minY dataBox, #maxY dataBox, #value tk)
          in
            if not (Real.isFinite u) orelse u < ~1.001 orelse u > 1.001 then []
            else
              let
                val (lblNode, _, _) = layoutMathNode (book, theme, #tickLabelSizePt theme, fg, #label tk)
                val gridLines =
                  if #showMajorGrid theme then
                    [seg3 (G3.pt3 (~1.0, u, backZ), G3.pt3 (1.0, u, backZ), gridCol, 0.5),
                     seg3 (G3.pt3 (backX, u, ~1.0), G3.pt3 (backX, u, 1.0), gridCol, 0.5)]
                  else []
                val tickMark = seg3 (G3.pt3 (frontX, u, backZ), G3.pt3 (frontX * 1.05, u, backZ), fg, 0.7)
                val tickLbl = Draw3d.Billboard3d {
                  anchor = G3.pt3 (frontX * 1.14, u, backZ),
                  offsetPt = G2.vec (0.0, 4.0),
                  node = lblNode
                }
              in
                gridLines @ [tickMark, tickLbl]
              end
          end) yTicks)

      val zGridAndTicks =
        List.concat (List.map (fn tk =>
          let val u = normAxis (#minZ dataBox, #maxZ dataBox, #value tk)
          in
            if not (Real.isFinite u) orelse u < ~1.001 orelse u > 1.001 then []
            else
              let
                val (lblNode, _, _) = layoutMathNode (book, theme, #tickLabelSizePt theme, fg, #label tk)
                val gridLines =
                  if #showMajorGrid theme then
                    [seg3 (G3.pt3 (~1.0, backY, u), G3.pt3 (1.0, backY, u), gridCol, 0.5),
                     seg3 (G3.pt3 (backX, ~1.0, u), G3.pt3 (backX, 1.0, u), gridCol, 0.5)]
                  else []
                val tickMark = seg3 (G3.pt3 (backX, frontY, u), G3.pt3 (backX, frontY * 1.05, u), fg, 0.7)
                val tickLbl = Draw3d.Billboard3d {
                  anchor = G3.pt3 (backX, frontY * 1.18, u),
                  offsetPt = G2.vec (~6.0, 0.0),
                  node = lblNode
                }
              in
                gridLines @ [tickMark, tickLbl]
              end
          end) zTicks)

      (* Primary front axis spines *)
      val spines = [
        seg3 (G3.pt3 (~1.0, frontY, backZ), G3.pt3 (1.0, frontY, backZ), fg, 0.9),
        seg3 (G3.pt3 (frontX, ~1.0, backZ), G3.pt3 (frontX, 1.0, backZ), fg, 0.9),
        seg3 (G3.pt3 (backX, frontY, ~1.0), G3.pt3 (backX, frontY, 1.0), fg, 0.9)
      ]

      fun axisTitle (txt, anchorPt, off) =
        if String.size txt = 0 then []
        else
          let val (n, _, _) = layoutMathNode (book, theme, #axisLabelSizePt theme, fg, txt)
          in [Draw3d.Billboard3d {anchor = anchorPt, offsetPt = off, node = n}] end

      val axisTitles =
        axisTitle (xLabel, G3.pt3 (0.0, frontY * 1.34, backZ), G2.vec (0.0, 10.0))
        @ axisTitle (yLabel, G3.pt3 (frontX * 1.34, 0.0, backZ), G2.vec (0.0, 10.0))
        @ axisTitle (zLabel, G3.pt3 (backX, frontY * 1.36, 0.0), G2.vec (~12.0, 0.0))
    in
      Draw3d.Group3d (
        [wallXY, wallXZ, wallYZ]
        @ xGridAndTicks @ yGridAndTicks @ zGridAndTicks
        @ spines @ axisTitles
      )
    end

  (* Build smooth finite unit vertex normals for a regular (nx+1) x (ny+1) grid,
     using one-sided differences adjacent to masked/NaN vertices and normalized tangents. *)
  fun computeGridNormals (nx : int, ny : int, pts : G3.point3 vector,
                          validAt : int -> bool) : G3.vec3 vector =
    let
      val stride = nx + 1
      fun idxOf (i, j) = j * stride + i
      fun ptAt (i, j) = Vector.sub (pts, idxOf (i, j))
      fun okAt (i, j) = validAt (idxOf (i, j))
    in
      Vector.tabulate (stride * (ny + 1), fn idx =>
        if not (validAt idx) then G3.unitZ
        else
          let
            val j = idx div stride
            val i = idx mod stride
            val iL = if i > 0 andalso okAt (i - 1, j) then i - 1 else i
            val iR = if i < nx andalso okAt (i + 1, j) then i + 1 else i
            val jD = if j > 0 andalso okAt (i, j - 1) then j - 1 else j
            val jU = if j < ny andalso okAt (i, j + 1) then j + 1 else j
            val du = G3.normalize3 (G3.diff3 (ptAt (iR, j), ptAt (iL, j)))
            val dv = G3.normalize3 (G3.diff3 (ptAt (i, jU), ptAt (i, jD)))
            val n = G3.cross3 (du, dv)
            val nm = G3.norm3 n
          in
            if Real.isFinite nm andalso nm > 1.0e~12 then G3.normalize3 n else G3.unitZ
          end)
    end

  (* Build a Mesh3d + optional floor contours for pre-evaluated explicit z = f(x, y) grid. *)
  fun buildSurface3dFromGrid {
        gridData : PlotContour.grid2d,
        wireframe : bool,
        floorContours : bool,
        cmap : (real * Color.t) list,
        opacity : real,
        dataBox : G3.box3,
        wireColor : Color.t,
        tagId : int
      } : Draw3d.node3d =
    let
      val g = gridData
      val nx = #nx g
      val ny = #ny g
      val x0 = #x0 g
      val x1 = #x1 g
      val y0 = #y0 g
      val y1 = #y1 g
    in
      if not (#hasFinite g) orelse Real.== (x0, x1) orelse Real.== (y0, y1) then
        Draw3d.Empty3d
      else
        let
          val stride = nx + 1
          val zLo = #minZ dataBox
          val zHi = #maxZ dataBox
          val cs = VizScale.Sequential cmap
          val vals = #values g

          val verts = Vector.tabulate (stride * (ny + 1), fn idx =>
            let
              val j = idx div stride
              val i = idx mod stride
              val x = PlotContour.gridCoord (x0, x1, nx, i)
              val y = PlotContour.gridCoord (y0, y1, ny, j)
              val z = Vector.sub (vals, idx)
              val zSafe = if Real.isFinite z then z else zLo
            in
              normPt dataBox (G3.pt3 (x, y, zSafe))
            end)

          val cols = Vector.tabulate (stride * (ny + 1), fn idx =>
            VizScale.sampleColor (cs, (zLo, zHi)) (Vector.sub (vals, idx)))

          val normals = computeGridNormals (nx, ny, verts, fn idx => Real.isFinite (Vector.sub (vals, idx)))

          fun buildTris (j, acc) =
            if j >= ny then Vector.fromList (List.rev acc)
            else
              let
                fun scanX (i, a) =
                  if i >= nx then a
                  else
                    let
                      val v00 = j * stride + i
                      val v10 = v00 + 1
                      val v01 = (j + 1) * stride + i
                      val v11 = v01 + 1
                    in
                      if Real.isFinite (Vector.sub (vals, v00))
                         andalso Real.isFinite (Vector.sub (vals, v10))
                         andalso Real.isFinite (Vector.sub (vals, v11))
                         andalso Real.isFinite (Vector.sub (vals, v01)) then
                        scanX (i + 1, (v00, v11, v01) :: (v00, v10, v11) :: a)
                      else scanX (i + 1, a)
                    end
              in
                buildTris (j + 1, scanX (0, acc))
              end

          val tris = buildTris (0, [])
          val shading =
            if wireframe then Draw3d.ShadedWireframe {wireColor = wireColor, wireWidthPt = 0.45}
            else Draw3d.HemisphereSmooth
          val meshNode = Draw3d.Tagged3d {
            id = tagId,
            role = "surface3d",
            child = Draw3d.Mesh3d {
              vertices = verts,
              normals = SOME normals,
              colors = cols,
              triangles = tris,
              shading = shading,
              opacity = opacity
            }
          }

          val contourNodes =
            if not floorContours orelse zHi <= zLo then []
            else
              let
                val nLvls = 7
              in
                List.concat (List.tabulate (nLvls, fn k =>
                  let
                    val frac = Real.fromInt (k + 1) / Real.fromInt (nLvls + 1)
                    val lvl = lerpSafe (zLo, zHi, frac)
                    val col = VizScale.sampleColor (cs, (zLo, zHi)) lvl
                    val lines = PlotContour.contourLines (g, lvl)
                  in
                    List.map (fn pts =>
                      Draw3d.Polyline3d {
                        points = Vector.fromList (List.map (fn (x, y) =>
                          let val p = normPt dataBox (G3.pt3 (x, y, zLo))
                          in G3.pt3 (#x p, #y p, ~0.996) end) pts),
                        color = col,
                        widthPt = 0.85,
                        dash = []
                      }) lines
                  end))
              end
        in
          if List.null contourNodes then meshNode
          else Draw3d.Group3d (contourNodes @ [meshNode])
        end
    end

  type param_grid3d = {
    nu : int,
    nv : int,
    rawPts : G3.point3 option vector
  }

  fun evalParametricGrid3d {
        uRange = (u0, u1),
        vRange = (v0, v1),
        grid = (nu0, nv0)
      } (f : real * real -> G3.point3) : param_grid3d =
    let
      val nu = clampGrid3d nu0
      val nv = clampGrid3d nv0
      val stride = nu + 1
      val rangesOk =
        Real.isFinite u0 andalso Real.isFinite u1
        andalso Real.isFinite v0 andalso Real.isFinite v1
      val rawPts = Vector.tabulate (stride * (nv + 1), fn idx =>
        if not rangesOk then NONE
        else
          let
            val j = idx div stride
            val i = idx mod stride
            val u = PlotContour.gridCoord (u0, u1, nu, i)
            val v = PlotContour.gridCoord (v0, v1, nv, j)
            val p = f (u, v) handle _ => G3.pt3 (nan, nan, nan)
          in
            if isFinitePt3 p then SOME p else NONE
          end)
    in
      {nu = nu, nv = nv, rawPts = rawPts}
    end

  (* Build Mesh3d for pre-evaluated parametric surface (u, v) -> point3. *)
  fun buildParametricSurface3dFromGrid {
        paramGrid : param_grid3d,
        wireframe : bool,
        cmap : (real * Color.t) list,
        opacity : real,
        dataBox : G3.box3,
        wireColor : Color.t,
        tagId : int
      } : Draw3d.node3d =
    let
      val nu = #nu paramGrid
      val nv = #nv paramGrid
      val rawPts = #rawPts paramGrid
      val stride = nu + 1
      val cs = VizScale.Sequential cmap
      val zLo = #minZ dataBox
      val zHi = #maxZ dataBox
      val verts = Vector.map (fn
          SOME p => normPt dataBox p
        | NONE => G3.origin3) rawPts
      val cols = Vector.map (fn
          SOME p => VizScale.sampleColor (cs, (zLo, zHi)) (#z p)
        | NONE => Color.black) rawPts
      val normals = computeGridNormals (nu, nv, verts, fn idx => Option.isSome (Vector.sub (rawPts, idx)))
      fun buildTris (j, acc) =
        if j >= nv then Vector.fromList (List.rev acc)
        else
          let
            fun scanX (i, a) =
              if i >= nu then a
              else
                let
                  val v00 = j * stride + i
                  val v10 = v00 + 1
                  val v01 = (j + 1) * stride + i
                  val v11 = v01 + 1
                in
                  case (Vector.sub (rawPts, v00), Vector.sub (rawPts, v10),
                        Vector.sub (rawPts, v11), Vector.sub (rawPts, v01)) of
                    (SOME _, SOME _, SOME _, SOME _) =>
                      scanX (i + 1, (v00, v11, v01) :: (v00, v10, v11) :: a)
                  | _ => scanX (i + 1, a)
                end
          in
            buildTris (j + 1, scanX (0, acc))
          end
      val shading =
        if wireframe then Draw3d.ShadedWireframe {wireColor = wireColor, wireWidthPt = 0.45}
        else Draw3d.HemisphereSmooth
    in
      Draw3d.Tagged3d {
        id = tagId,
        role = "surface3d",
        child = Draw3d.Mesh3d {
          vertices = verts,
          normals = SOME normals,
          colors = cols,
          triangles = buildTris (0, []),
          shading = shading,
          opacity = opacity
        }
      }
    end

  (* Build complex Riemann surface: z = min(|f(w)|, maxModulus), color = Oklch arg(f(w)). *)
  fun buildComplexSurface3d {
        reRange = (reA, reB),
        imRange = (imA, imB),
        grid = (nx0, ny0),
        maxModulus : real,
        opacity : real,
        dataBox : G3.box3,
        tagId : int,
        f : Complex.t -> Complex.t
      } : Draw3d.node3d =
    if not (Real.isFinite reA) orelse not (Real.isFinite reB)
       orelse not (Real.isFinite imA) orelse not (Real.isFinite imB)
       orelse Real.== (reA, reB) orelse Real.== (imA, imB) then Draw3d.Empty3d
    else
      let
        val (re0, re1) = if reA <= reB then (reA, reB) else (reB, reA)
        val (im0, im1) = if imA <= imB then (imA, imB) else (imB, imA)
        val nx = clampGrid3d nx0
        val ny = clampGrid3d ny0
        val stride = nx + 1
        val cap = if Real.isFinite maxModulus andalso maxModulus > 0.0 then maxModulus else 5.0
        fun isPole w =
          PlotContour.isInfReal (#re w) orelse PlotContour.isInfReal (#im w)
        fun isValidComplex w =
          isPole w orelse not (Complex.isNan w)
        val evals = Vector.tabulate (stride * (ny + 1), fn idx =>
          let
            val j = idx div stride
            val i = idx mod stride
            val re = PlotContour.gridCoord (re0, re1, nx, i)
            val im = PlotContour.gridCoord (im0, im1, ny, j)
            val w = f (Complex.rect (re, im)) handle _ => Complex.rect (nan, nan)
          in
            (re, im, w, isValidComplex w)
          end)
        val verts = Vector.map (fn (re, im, w, ok) =>
          let
            val mag =
              if not ok then 0.0
              else if Complex.isFinite w then
                let val a = Complex.abs w
                in if Real.isFinite a then Real.min (cap, a) else cap end
              else cap
          in
            normPt dataBox (G3.pt3 (re, im, mag))
          end) evals
        val cols = Vector.map (fn (_, _, w, _) =>
          PlotContour.complexDomainColor (w, false, true)) evals
        val normals = computeGridNormals (nx, ny, verts, fn idx => #4 (Vector.sub (evals, idx)))
        fun buildTris (j, acc) =
          if j >= ny then Vector.fromList (List.rev acc)
          else
            let
              fun scanX (i, a) =
                if i >= nx then a
                else
                  let
                    val v00 = j * stride + i
                    val v10 = v00 + 1
                    val v01 = (j + 1) * stride + i
                    val v11 = v01 + 1
                  in
                    if #4 (Vector.sub (evals, v00))
                       andalso #4 (Vector.sub (evals, v10))
                       andalso #4 (Vector.sub (evals, v11))
                       andalso #4 (Vector.sub (evals, v01)) then
                      scanX (i + 1, (v00, v11, v01) :: (v00, v10, v11) :: a)
                    else scanX (i + 1, a)
                  end
            in
              buildTris (j + 1, scanX (0, acc))
            end
      in
        Draw3d.Tagged3d {
          id = tagId,
          role = "surface3d",
          child = Draw3d.Mesh3d {
            vertices = verts,
            normals = SOME normals,
            colors = cols,
            triangles = buildTris (0, []),
            shading = Draw3d.HemisphereSmooth,
            opacity = opacity
          }
        }
      end

  (* Build 3D vector field arrows. *)
  fun buildQuiver3d {
        box : G3.box3,
        grid = (nx0, ny0, nz0),
        color : Color.t,
        dataBox : G3.box3,
        f : G3.point3 -> G3.vec3
      } : Draw3d.node3d =
    if not (Real.isFinite (#minX box)) orelse not (Real.isFinite (#maxX box))
       orelse not (Real.isFinite (#minY box)) orelse not (Real.isFinite (#maxY box))
       orelse not (Real.isFinite (#minZ box)) orelse not (Real.isFinite (#maxZ box)) then
      Draw3d.Empty3d
    else
      let
        val nx = Int.max (1, Int.min (maxQuiver3d, nx0))
        val ny = Int.max (1, Int.min (maxQuiver3d, ny0))
        val nz = Int.max (1, Int.min (maxQuiver3d, nz0))
        fun stepPos (lo, hi, n, i) =
          if n <= 1 then lerpSafe (lo, hi, 0.5)
          else lerpSafe (lo, hi, Real.fromInt i / Real.fromInt (n - 1))
        val raw = ref ([] : (G3.point3 * G3.vec3 * real) list)
        val maxMagR = ref 0.0
        fun loopZ k =
          if k >= nz then ()
          else
            let val z = stepPos (#minZ box, #maxZ box, nz, k)
                fun loopY j =
                  if j >= ny then ()
                  else
                    let val y = stepPos (#minY box, #maxY box, ny, j)
                        fun loopX i =
                          if i >= nx then ()
                          else
                            let
                              val x = stepPos (#minX box, #maxX box, nx, i)
                              val p = G3.pt3 (x, y, z)
                              val v = f p handle _ => G3.zeroVec3
                              val nv = normVec dataBox v
                              val m = G3.norm3 nv
                            in
                              if Real.isFinite m andalso m > 0.0 then (
                                raw := (normPt dataBox p, G3.normalize3 nv, m) :: !raw;
                                if m > !maxMagR then maxMagR := m else ()
                              ) else ();
                              loopX (i + 1)
                            end
                    in loopX 0; loopY (j + 1) end
            in loopY 0; loopZ (k + 1) end
        val () = loopZ 0
        val cellSpan = 1.4 / Real.fromInt (Int.max (nx, Int.max (ny, nz)))
        val maxM = !maxMagR
        val arrows =
          if maxM <= 0.0 then Vector.fromList []
          else
            Vector.fromList (List.map (fn (p, unitV, m) =>
              {origin = p, dir = G3.scale3 (cellSpan * (m / maxM), unitV), color = color})
              (List.rev (!raw)))
      in
        Draw3d.Arrows3d {arrows = arrows, widthPt = 1.0, headSizePt = 4.5}
      end

  (* Integrate 3D ODE trajectories for attractors like Lorenz with shared step budget. *)
  fun solveOdeTrajectories3d {
        initials : G3.point3 list,
        tSpan = (t0, t1),
        odeOptions : Ode.options
      } (rhs3 : real * G3.point3 -> G3.vec3) : G3.point3 vector list =
    if not (Real.isFinite t0) orelse not (Real.isFinite t1) then []
    else
      let
        val remStepsR = ref 100000
        fun take (0, _) = []
          | take (_, []) = []
          | take (k, x :: xs) = x :: take (k - 1, xs)
        fun solveOne (p0 : G3.point3) : G3.point3 vector option =
          if !remStepsR <= 0 orelse not (isFinitePt3 p0) then NONE
          else
            let
              val stepCap = Int.max (1, Int.min (!remStepsR, #maxSteps odeOptions))
              val capped : Ode.options = {
                method = #method odeOptions,
                rtol = #rtol odeOptions,
                atol = #atol odeOptions,
                minStep = #minStep odeOptions,
                maxStep = #maxStep odeOptions,
                initialStep = #initialStep odeOptions,
                maxSteps = stepCap
              }
              val sol = Ode.solveIvp capped {
                rhs = fn (t, yv) =>
                  let
                    val v = rhs3 (t, G3.pt3 (RealVector.sub (yv, 0), RealVector.sub (yv, 1), RealVector.sub (yv, 2)))
                            handle _ => G3.vec3 (nan, nan, nan)
                  in
                    RealVector.fromList [#dx v, #dy v, #dz v]
                  end,
                t0 = t0,
                t1 = t1,
                y0 = RealVector.fromList [#x p0, #y p0, #z p0]
              }
              val () = remStepsR := Int.max (0, !remStepsR - Int.max (1, #stepsTaken sol))
              val ts = #ts sol
              val nt = RealVector.length ts
            in
              if nt < 2 then NONE
              else
                let
                  val tEnd = RealVector.sub (ts, nt - 1)
                  val nSamp = Int.min (600, Int.max (nt, 200))
                  fun collect (k, acc) =
                    if k > nSamp then List.rev acc
                    else
                      let
                        val t = lerpSafe (t0, tEnd, Real.fromInt k / Real.fromInt nSamp)
                        val yv = #eval sol t handle _ => RealVector.fromList [nan, nan, nan]
                        val p = G3.pt3 (RealVector.sub (yv, 0), RealVector.sub (yv, 1), RealVector.sub (yv, 2))
                      in
                        if isFinitePt3 p then collect (k + 1, p :: acc)
                        else List.rev acc
                      end
                  val pts = collect (0, [])
                in
                  case pts of
                    _ :: _ :: _ => SOME (Vector.fromList pts)
                  | _ => NONE
                end
            end
            handle _ => NONE
      in
        List.mapPartial solveOne (take (64, initials))
      end
end
