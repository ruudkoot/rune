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

  fun padBox3 (b : G3.box3) : G3.box3 =
    let
      fun fixAxis (lo, hi) =
        if not (Real.isFinite lo) orelse not (Real.isFinite hi) then (~1.0, 1.0)
        else if hi - lo <= 1.0e~12 then (lo - 1.0, hi + 1.0)
        else (lo, hi)
      val (x0, x1) = fixAxis (#minX b, #maxX b)
      val (y0, y1) = fixAxis (#minY b, #maxY b)
      val (z0, z1) = fixAxis (#minZ b, #maxZ b)
    in
      {minX = x0, maxX = x1, minY = y0, maxY = y1, minZ = z0, maxZ = z1}
    end

  (* Map data-space box3 into normalized [-1, 1]^3 cube for uniform camera framing. *)
  fun normPt (b : G3.box3) ({x, y, z} : G3.point3) : G3.point3 =
    let
      val nx = ~1.0 + 2.0 * (x - #minX b) / Real.max (1.0e~15, #maxX b - #minX b)
      val ny = ~1.0 + 2.0 * (y - #minY b) / Real.max (1.0e~15, #maxY b - #minY b)
      val nz = ~1.0 + 2.0 * (z - #minZ b) / Real.max (1.0e~15, #maxZ b - #minZ b)
    in
      G3.pt3 (nx, ny, nz)
    end

  fun normVec (b : G3.box3) ({dx, dy, dz} : G3.vec3) : G3.vec3 =
    G3.vec3 (
      2.0 * dx / Real.max (1.0e~15, #maxX b - #minX b),
      2.0 * dy / Real.max (1.0e~15, #maxY b - #minY b),
      2.0 * dz / Real.max (1.0e~15, #maxZ b - #minZ b)
    )

  fun layoutMathNode (book : FontBook.t, theme : PlotTheme.t, sizePt : real,
                      color : Color.t, text : string) : Draw.node * real * real =
    let
      val para = FontLayout.layoutMixedMath {
        book = book,
        typeface = #typeface (#base theme),
        sizePt = sizePt,
        maxWidthPt = NONE,
        lineHeightFactor = 1.15,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = FontLayout.AlignLeft,
        tabularNums = true
      } text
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

      fun mapAxis (lo, hi, v) = ~1.0 + 2.0 * (v - lo) / Real.max (1.0e~15, hi - lo)

      val xGridAndTicks =
        List.concat (List.map (fn tk =>
          let val u = mapAxis (#minX dataBox, #maxX dataBox, #value tk)
          in
            if u < ~1.001 orelse u > 1.001 then []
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
          let val u = mapAxis (#minY dataBox, #maxY dataBox, #value tk)
          in
            if u < ~1.001 orelse u > 1.001 then []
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
          let val u = mapAxis (#minZ dataBox, #maxZ dataBox, #value tk)
          in
            if u < ~1.001 orelse u > 1.001 then []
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

  (* Build smooth vertex normals for a regular (nx+1) x (ny+1) grid of points. *)
  fun computeGridNormals (nx : int, ny : int, pts : G3.point3 vector) : G3.vec3 vector =
    let
      val stride = nx + 1
      fun ptAt (i, j) = Vector.sub (pts, j * stride + i)
    in
      Vector.tabulate (stride * (ny + 1), fn idx =>
        let
          val j = idx div stride
          val i = idx mod stride
          val iL = Int.max (0, i - 1)
          val iR = Int.min (nx, i + 1)
          val jD = Int.max (0, j - 1)
          val jU = Int.min (ny, j + 1)
          val du = G3.diff3 (ptAt (iR, j), ptAt (iL, j))
          val dv = G3.diff3 (ptAt (i, jU), ptAt (i, jD))
          val n = G3.cross3 (du, dv)
        in
          if G3.norm3 n > 1.0e~12 then G3.normalize3 n else G3.unitZ
        end)
    end

  (* Build a Mesh3d + optional floor contours for explicit z = f(x, y). *)
  fun buildSurface3d {
        xRange = (x0, x1),
        yRange = (y0, y1),
        grid = (nx0, ny0),
        wireframe : bool,
        floorContours : bool,
        cmap : (real * Color.t) list,
        opacity : real,
        dataBox : G3.box3,
        wireColor : Color.t,
        tagId : int,
        f : real * real -> real
      } : Draw3d.node3d =
    let
      val nx = clampGrid3d nx0
      val ny = clampGrid3d ny0
      val g = PlotContour.evalGrid {xRange = (x0, x1), yRange = (y0, y1), grid = (nx, ny)} f
      val stride = nx + 1
      val dx = (x1 - x0) / Real.fromInt nx
      val dy = (y1 - y0) / Real.fromInt ny
      val zLo = #minZ dataBox
      val zHi = #maxZ dataBox
      val cs = VizScale.Sequential cmap

      val verts = Vector.tabulate (stride * (ny + 1), fn idx =>
        let
          val j = idx div stride
          val i = idx mod stride
          val x = x0 + Real.fromInt i * dx
          val y = y0 + Real.fromInt j * dy
          val z = PlotContour.gridSub (g, i, j)
          val zSafe = if Real.isFinite z then z else zLo
        in
          normPt dataBox (G3.pt3 (x, y, zSafe))
        end)

      val cols = Vector.tabulate (stride * (ny + 1), fn idx =>
        let
          val j = idx div stride
          val i = idx mod stride
          val z = PlotContour.gridSub (g, i, j)
        in
          VizScale.sampleColor (cs, (zLo, zHi)) z
        end)

      val normals = computeGridNormals (nx, ny, verts)

      fun buildTris (j, acc) =
        if j >= ny then Vector.fromList (List.rev acc)
        else
          let
            fun scanX (i, a) =
              if i >= nx then a
              else
                let
                  val z00 = PlotContour.gridSub (g, i, j)
                  val z10 = PlotContour.gridSub (g, i + 1, j)
                  val z11 = PlotContour.gridSub (g, i + 1, j + 1)
                  val z01 = PlotContour.gridSub (g, i, j + 1)
                in
                  if Real.isFinite z00 andalso Real.isFinite z10
                     andalso Real.isFinite z11 andalso Real.isFinite z01 then
                    let
                      val v00 = j * stride + i
                      val v10 = v00 + 1
                      val v01 = (j + 1) * stride + i
                      val v11 = v01 + 1
                    in
                      scanX (i + 1, (v00, v11, v01) :: (v00, v10, v11) :: a)
                    end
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
        if not floorContours orelse not (#hasFinite g) orelse zHi <= zLo then []
        else
          let
            val nLvls = 7
          in
            List.concat (List.tabulate (nLvls, fn k =>
              let
                val lvl = zLo + (Real.fromInt (k + 1) / Real.fromInt (nLvls + 1)) * (zHi - zLo)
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

  (* Build Mesh3d for parametric surface (u, v) -> point3. *)
  fun buildParametricSurface3d {
        uRange = (u0, u1),
        vRange = (v0, v1),
        grid = (nu0, nv0),
        wireframe : bool,
        cmap : (real * Color.t) list,
        opacity : real,
        dataBox : G3.box3,
        wireColor : Color.t,
        tagId : int,
        f : real * real -> G3.point3
      } : Draw3d.node3d =
    let
      val nu = clampGrid3d nu0
      val nv = clampGrid3d nv0
      val stride = nu + 1
      val du = (u1 - u0) / Real.fromInt nu
      val dv = (v1 - v0) / Real.fromInt nv
      val rawPts = Vector.tabulate (stride * (nv + 1), fn idx =>
        let
          val j = idx div stride
          val i = idx mod stride
          val u = u0 + Real.fromInt i * du
          val v = v0 + Real.fromInt j * dv
          val p = f (u, v) handle _ => G3.pt3 (nan, nan, nan)
        in
          if isFinitePt3 p then SOME p else NONE
        end)
      val cs = VizScale.Sequential cmap
      val zLo = #minZ dataBox
      val zHi = #maxZ dataBox
      val verts = Vector.map (fn
          SOME p => normPt dataBox p
        | NONE => G3.origin3) rawPts
      val cols = Vector.map (fn
          SOME p => VizScale.sampleColor (cs, (zLo, zHi)) (#z p)
        | NONE => Color.black) rawPts
      val normals = computeGridNormals (nu, nv, verts)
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
        reRange = (re0, re1),
        imRange = (im0, im1),
        grid = (nx0, ny0),
        maxModulus : real,
        opacity : real,
        dataBox : G3.box3,
        tagId : int,
        f : Complex.t -> Complex.t
      } : Draw3d.node3d =
    let
      val nx = clampGrid3d nx0
      val ny = clampGrid3d ny0
      val stride = nx + 1
      val dre = (re1 - re0) / Real.fromInt nx
      val dim = (im1 - im0) / Real.fromInt ny
      val cap = if Real.isFinite maxModulus andalso maxModulus > 0.0 then maxModulus else 5.0
      val evals = Vector.tabulate (stride * (ny + 1), fn idx =>
        let
          val j = idx div stride
          val i = idx mod stride
          val re = re0 + Real.fromInt i * dre
          val im = im0 + Real.fromInt j * dim
          val w = f (Complex.rect (re, im)) handle _ => Complex.rect (nan, nan)
        in
          (re, im, w)
        end)
      val verts = Vector.map (fn (re, im, w) =>
        let
          val mag =
            if Complex.isFinite w then Real.min (cap, Complex.abs w)
            else cap
        in
          normPt dataBox (G3.pt3 (re, im, mag))
        end) evals
      val cols = Vector.map (fn (_, _, w) =>
        PlotContour.complexDomainColor (w, false, true)) evals
      val normals = computeGridNormals (nx, ny, verts)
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
                  scanX (i + 1, (v00, v11, v01) :: (v00, v10, v11) :: a)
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
    let
      val nx = Int.max (1, Int.min (maxQuiver3d, nx0))
      val ny = Int.max (1, Int.min (maxQuiver3d, ny0))
      val nz = Int.max (1, Int.min (maxQuiver3d, nz0))
      fun stepPos (lo, hi, n, i) =
        if n <= 1 then 0.5 * (lo + hi)
        else lo + Real.fromInt i * (hi - lo) / Real.fromInt (n - 1)
      val raw = ref ([] : (G3.point3 * G3.vec3) list)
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
                            if Real.isFinite m andalso m > 1.0e~12 then (
                              raw := (normPt dataBox p, nv) :: !raw;
                              if m > !maxMagR then maxMagR := m else ()
                            ) else ();
                            loopX (i + 1)
                          end
                  in loopX 0; loopY (j + 1) end
          in loopY 0; loopZ (k + 1) end
      val () = loopZ 0
      val cellSpan = 1.4 / Real.fromInt (Int.max (nx, Int.max (ny, nz)))
      val scale = if !maxMagR > 1.0e~12 then cellSpan / !maxMagR else 1.0
      val arrows = Vector.fromList (List.map (fn (p, v) =>
        {origin = p, dir = G3.scale3 (scale, v), color = color}) (List.rev (!raw)))
    in
      Draw3d.Arrows3d {arrows = arrows, widthPt = 1.0, headSizePt = 4.5}
    end

  (* Integrate 3D ODE trajectories for attractors like Lorenz. *)
  fun solveOdeTrajectories3d {
        initials : G3.point3 list,
        tSpan = (t0, t1),
        odeOptions : Ode.options
      } (rhs3 : real * G3.point3 -> G3.vec3) : G3.point3 vector list =
    if not (Real.isFinite t0) orelse not (Real.isFinite t1) then []
    else
      let
        val capped : Ode.options = {
          method = #method odeOptions,
          rtol = #rtol odeOptions,
          atol = #atol odeOptions,
          minStep = #minStep odeOptions,
          maxStep = #maxStep odeOptions,
          initialStep = #initialStep odeOptions,
          maxSteps = Int.max (1, Int.min (100000, #maxSteps odeOptions))
        }
        fun take (0, _) = []
          | take (_, []) = []
          | take (k, x :: xs) = x :: take (k - 1, xs)
        fun solveOne (p0 : G3.point3) : G3.point3 vector option =
          if not (isFinitePt3 p0) then NONE
          else
            let
              val sol = Ode.solveIvp capped {
                rhs = fn (t, yv) =>
                  let
                    val v = rhs3 (t, G3.pt3 (Vector.sub (yv, 0), Vector.sub (yv, 1), Vector.sub (yv, 2)))
                            handle _ => G3.vec3 (nan, nan, nan)
                  in
                    Vector.fromList [#dx v, #dy v, #dz v]
                  end,
                t0 = t0,
                t1 = t1,
                y0 = Vector.fromList [#x p0, #y p0, #z p0]
              }
              val ts = #ts sol
              val nt = Vector.length ts
            in
              if nt < 2 then NONE
              else
                let
                  val tEnd = Vector.sub (ts, nt - 1)
                  val nSamp = Int.min (600, Int.max (nt, 200))
                  fun collect (k, acc) =
                    if k > nSamp then List.rev acc
                    else
                      let
                        val t = t0 + Real.fromInt k * (tEnd - t0) / Real.fromInt nSamp
                        val yv = #eval sol t handle _ => Vector.fromList [nan, nan, nan]
                        val p = G3.pt3 (Vector.sub (yv, 0), Vector.sub (yv, 1), Vector.sub (yv, 2))
                      in
                        if isFinitePt3 p then collect (k + 1, p :: acc)
                        else List.rev acc
                      end
                  val pts = collect (0, [])
                in
                  if List.length pts >= 2 then SOME (Vector.fromList pts) else NONE
                end
            end
            handle _ => NONE
      in
        List.mapPartial solveOne (take (64, initials))
      end
end
