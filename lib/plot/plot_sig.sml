(* State-of-the-art functional mathematical and statistical 2D/3D plotting
   library with delayed adaptive SML closure sampling, pole splitting,
   Marching Squares contours, Jobard-Lefer streamlines, ODE phase portraits,
   Oklch complex domain coloring, R statistical layers, multi-panel grids,
   and pure native Draw.scene / Image.t output.

   Area: Graphics *)
signature PLOT =
sig
  (* ---- Types ---- *)

  (* Immutable 2D mathematical or statistical plot layer with delayed adaptive sampling. *)
  type layer2d

  (* Immutable 3D mathematical plot layer lowered to `Draw3d.scene3d`. *)
  type layer3d

  (* Configured single 2D coordinate panel containing one or more `layer2d` overlays. *)
  type plot2d

  (* Configured single 3D coordinate panel with orbit camera and hidden-surface mode. *)
  type plot3d

  (* Composable single-panel or multi-panel figure layout unified with `VizFigure.t`. *)
  type figure = VizFigure.t

  (* Point marker glyph rendered on scatter, bubble, line, error-bar, and Q-Q layers. *)
  datatype marker =
      MarkerCircle   (* Filled circular point marker. *)
    | MarkerSquare   (* Filled axis-aligned square marker. *)
    | MarkerTriangle (* Filled upward equilateral triangle marker. *)
    | MarkerDiamond  (* Filled rotated diamond marker. *)
    | MarkerPlus     (* Stroked horizontal-and-vertical plus crosshair. *)
    | MarkerCross    (* Stroked diagonal cross marker. *)
    | MarkerNone     (* Suppresses point markers. *)

  (* Legend box placement relative to the 2D plot area. *)
  datatype legend_pos =
      LegendAuto         (* Places legend automatically inside top-right or outside right when crowded. *)
    | LegendTopRight     (* Inside upper-right corner of the plot panel. *)
    | LegendTopLeft      (* Inside upper-left corner of the plot panel. *)
    | LegendBottomRight  (* Inside lower-right corner of the plot panel. *)
    | LegendBottomLeft   (* Inside lower-left corner of the plot panel. *)
    | LegendOutsideRight (* Outside to the right of the plot panel in reserved margin space. *)
    | LegendNone         (* Suppresses legend rendering even when series labels are present. *)

  (* ---- 2D Mathematical Function Layers (delayed adaptive sampling) ---- *)

  (* `fun2d f` creates an adaptive 2D curve layer sampling `y = f x` over the resolved X domain.

     Figure: Sine curve `y = sin x` over the default domain.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Sine curve $y = \\sin(x)$" (plot2d [fun2d Math.sin]))))

     Example: `let val sc = toDraw (FontBook.default ()) (single (plot2d [fun2d Math.sin])) in #widthPt sc > 0.0 end` *)
  val fun2d : (real -> real) -> layer2d

  (* `fun2dRange ((a, b), f)` creates an adaptive 2D curve layer for `y = f x` over `[a, b]` with pole splitting.

     Figure: Tangent curve `y = tan x` on `[~4, 4]` with pole splitting at asymptotes.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Pole splitting: $y = \\tan(x)$"
               (withYLim (~6.0, 6.0)
                 (plot2d [fun2dRange ((~4.0, 4.0), Math.tan)]))))) *)
  val fun2dRange : (real * real) * (real -> real) -> layer2d

  (* `funBand2d ((a, b), fLo, fHi)` creates a shaded band between `fLo x` and `fHi x` over `[a, b]`.

     Figure: Shaded envelope `sin x +/- 0.3` around `sin x` over `[0, 2pi]`.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Function band $\\sin(x) \\pm 0.3$"
               (plot2d [
                 funBand2d ((0.0, 6.28318),
                   fn x => Math.sin x - 0.3, fn x => Math.sin x + 0.3),
                 fun2dRange ((0.0, 6.28318), Math.sin)
               ])))) *)
  val funBand2d : (real * real) * (real -> real) * (real -> real) -> layer2d

  (* `parametric2d ((t0, t1), f)` creates an adaptive 2D parametric curve `(x, y) = f t` over `[t0, t1]`.

     Figure: Lissajous curve `(sin (3 t), sin (2 t))` over `[0, 2pi]` with equal aspect ratio.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withAspectEqual true
               (withTitle "Lissajous $(\\sin 3t, \\sin 2t)$"
                 (plot2d [
                   parametric2d ((0.0, 6.283185),
                     fn t => (Math.sin (3.0 * t), Math.sin (2.0 * t)))
                 ]))))) *)
  val parametric2d : (real * real) * (real -> real * real) -> layer2d

  (* `polar2d ((th0, th1), f)` creates an adaptive 2D polar curve `r = f theta` over `[th0, th1]`.

     Figure: Four-petal polar rose `r = cos (2 theta)` over `[0, 2pi]`.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withAspectEqual true
               (withTitle "Polar rose $r = \\cos(2\\theta)$"
                 (plot2d [
                   polar2d ((0.0, 6.283185), fn th => Math.cos (2.0 * th))
                 ]))))) *)
  val polar2d : (real * real) * (real -> real) -> layer2d

  (* `implicit2d (cfg, f)` extracts the zero contour `f (x, y) = 0` via asymptotic-decider Marching Squares.

     Figure: Implicit Cassini oval zero contour `(x^2 + y^2)^2 - 2(x^2 - y^2) = 0.1`.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withAspectEqual true
               (withTitle "Implicit Cassini oval"
                 (plot2d [
                   implicit2d (
                     {xRange = (~1.7, 1.7), yRange = (~1.1, 1.1), grid = (48, 48)},
                     fn (x, y) =>
                       let val r2 = x * x + y * y
                       in r2 * r2 - 2.0 * (x * x - y * y) - 0.1 end)
                 ]))))) *)
  val implicit2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> real) -> layer2d

  (* `inequality2d (cfg, pred)` shades the 2D region where `pred (x, y)` holds over the specified grid.

     Figure: Shaded feasible region `x^2 + y^2 <= 4` above the parabola `y = x^2 - 1`.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withAspectEqual true
               (withTitle "Feasible region $x^2 + y^2 \\le 4,\\; y \\ge x^2 - 1$"
                 (plot2d [
                   inequality2d (
                     {xRange = (~2.2, 2.2), yRange = (~1.5, 2.2), grid = (56, 56)},
                     fn (x, y) => x * x + y * y <= 4.0 andalso y >= x * x - 1.0)
                 ]))))) *)
  val inequality2d : {xRange : real * real, yRange : real * real, grid : int * int} * (real * real -> bool) -> layer2d

  (* `contour2d (cfg, f)` draws Marching Squares contour lines, optional filled isobands, and inline labels for `f`.

     Figure (lines): Unfilled Marching Squares contour lines of `sin x * cos y` with inline level labels.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Contour lines $z = \\sin(x)\\cos(y)$"
               (plot2d [
                 contour2d ({
                   xRange = (~3.14159, 3.14159), yRange = (~3.14159, 3.14159),
                   grid = (40, 40), levels = 8, filled = false, showLabels = true
                 }, fn (x, y) => Math.sin x * Math.cos y)
               ]))))

     Figure (filled): Filled Marching Squares isobands of `sin x * cos y` with inline labels and colorbar.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Filled contours $z = \\sin(x)\\cos(y)$"
               (plot2d [
                 contour2d ({
                   xRange = (~3.14159, 3.14159), yRange = (~3.14159, 3.14159),
                   grid = (36, 36), levels = 8, filled = true, showLabels = true
                 }, fn (x, y) => Math.sin x * Math.cos y)
               ])))) *)
  val contour2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int,
    levels : int,
    filled : bool,
    showLabels : bool
  } * (real * real -> real) -> layer2d

  (* `quiver2d (cfg, vf)` draws a 2D vector arrow field for `(u, v) = vf (x, y)` on a regular grid.

     Figure: Rotational 2D vector field `(~y, x)` sampled on a 14x14 grid.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withAspectEqual true
               (withTitle "Rotational vector field $(-y, x)$"
                 (plot2d [
                   quiver2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), grid = (14, 14)},
                     fn (x, y) => (~y, x))
                 ]))))) *)
  val quiver2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int
  } * (real * real -> real * real) -> layer2d

  (* `stream2d (cfg, vf)` traces evenly spaced Jobard-Lefer (1997) streamlines for 2D vector field `vf`.

     Figure: Evenly spaced Jobard-Lefer streamlines for a damped vortex flow field.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withAspectEqual true
               (withTitle "Jobard-Lefer streamlines"
                 (plot2d [
                   stream2d ({xRange = (~2.0, 2.0), yRange = (~2.0, 2.0), density = 1.0},
                     fn (x, y) => (~y - 0.15 * x, x - 0.15 * y))
                 ]))))) *)
  val stream2d : {
    xRange : real * real,
    yRange : real * real,
    density : real
  } * (real * real -> real * real) -> layer2d

  (* `odeDirectionField2d (cfg, slope)` draws a 2D direction field for scalar ODE `y' = slope (x, y)`.

     Figure: Direction field for the scalar ODE `y' = y - x^2 + 1`.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Direction field $y' = y - x^2 + 1$"
               (plot2d [
                 odeDirectionField2d (
                   {xRange = (~2.0, 2.0), yRange = (~2.0, 3.0), grid = (16, 14)},
                   fn (x, y) => y - x * x + 1.0)
               ])))) *)
  val odeDirectionField2d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int
  } * (real * real -> real) -> layer2d

  (* `odePhase2d (cfg, rhs)` integrates autonomous 2D ODE trajectories from `#initials cfg` via `Ode.solveIvp`.

     Figure: Damped pendulum phase portrait integrated with `Ode.solveIvp` over a direction field.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Damped pendulum phase portrait"
               (plot2d [
                 withOpacity 0.35 (
                   odeDirectionField2d (
                     {xRange = (~3.0, 3.0), yRange = (~2.5, 2.5), grid = (15, 13)},
                     fn (x, y) => ~0.3 * y - Math.sin x)),
                 odePhase2d ({
                   xRange = (~3.0, 3.0), yRange = (~2.5, 2.5),
                   initials = [(~2.5, 1.5), (0.0, 2.0), (2.5, ~1.5), (~1.2, ~1.8)],
                   tSpan = (0.0, 12.0), odeOptions = Ode.defaultOptions
                 }, fn (x, y) => (y, ~0.3 * y - Math.sin x))
               ])))) *)
  val odePhase2d : {
    xRange : real * real,
    yRange : real * real,
    initials : (real * real) list,
    tSpan : real * real,
    odeOptions : Ode.options
  } * (real * real -> real * real) -> layer2d

  (* `complexDomain (cfg, f)` renders perceptual `Oklch` domain coloring of complex map `f` with optional contours.

     Figure: Perceptual `Oklch` complex domain coloring of `(z^2 - 1) / (z + 2i)` with phase and modulus contours.

         let
           fun f z =
             Complex.divide (
               Complex.sub (Complex.mul (z, z), Complex.one),
               Complex.add (z, Complex.rect (0.0, 2.0)))
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withAspectEqual true
                 (withTitle "Complex domain $f(z) = \\frac{z^2 - 1}{z + 2i}$"
                   (plot2d [
                     complexDomain ({
                       reRange = (~2.5, 2.5), imRange = (~3.0, 2.0),
                       grid = (120, 120), phaseContours = true, modContours = true
                     }, f)
                   ])))))
         end *)
  val complexDomain : {
    reRange : real * real,
    imRange : real * real,
    grid : int * int,
    phaseContours : bool,
    modContours : bool
  } * (Complex.t -> Complex.t) -> layer2d

  (* ---- 3D Mathematical Function Layers ---- *)

  (* `curve3d ((t0, t1), f)` creates an adaptive 3D space curve `p = f t` over `[t0, t1]`.

     Figure: 3D trefoil knot space curve `(sin t + 2 sin 2t, cos t - 2 cos 2t, -sin 3t)`.

         toDraw (FontBook.default ())
           (single3d (withSizePt3d (400.0, 260.0)
             (withTitle3d "3D trefoil knot"
               (plot3d [
                 curve3d ((0.0, 6.283185), fn t =>
                   Geom3d.pt3 (
                     Math.sin t + 2.0 * Math.sin (2.0 * t),
                     Math.cos t - 2.0 * Math.cos (2.0 * t),
                     ~(Math.sin (3.0 * t))))
               ])))) *)
  val curve3d : (real * real) * (real -> Geom3d.point3) -> layer3d

  (* `surface3d (cfg, f)` creates a colormap-shaded 3D surface `z = f (x, y)` with optional wireframe and floor contours.

     Figure: Sombrero surface `z = sin(r) / r` with wireframe mesh and projected floor contours.

         toDraw (FontBook.default ())
           (single3d (withSizePt3d (400.0, 260.0)
             (withTitle3d "Sombrero $z = \\sin(r)/r$"
               (plot3d [
                 surface3d ({
                   xRange = (~6.0, 6.0), yRange = (~6.0, 6.0),
                   grid = (11, 11), wireframe = true, floorContours = true
                 }, fn (x, y) =>
                   let val r = Math.sqrt (x * x + y * y)
                   in if r < 1.0e~6 then 1.0 else Math.sin r / r end)
               ])))) *)
  val surface3d : {
    xRange : real * real,
    yRange : real * real,
    grid : int * int,
    wireframe : bool,
    floorContours : bool
  } * (real * real -> real) -> layer3d

  (* `parametricSurface3d (cfg, f)` creates a shaded 3D parametric surface `p = f (u, v)`.

     Figure: Shaded 3D parametric torus surface with wireframe overlay.

         toDraw (FontBook.default ())
           (single3d (withSizePt3d (400.0, 260.0)
             (withTitle3d "Parametric 3D torus"
               (plot3d [
                 parametricSurface3d ({
                   uRange = (0.0, 6.283185), vRange = (0.0, 6.283185),
                   grid = (14, 10), wireframe = true
                 }, fn (u, v) =>
                   let val c = 2.0 + 0.7 * Math.cos v
                   in Geom3d.pt3 (c * Math.cos u, c * Math.sin u, 0.7 * Math.sin v) end)
               ])))) *)
  val parametricSurface3d : {
    uRange : real * real,
    vRange : real * real,
    grid : int * int,
    wireframe : bool
  } * (real * real -> Geom3d.point3) -> layer3d

  (* `complexSurface3d (cfg, f)` plots height `min(|f(z)|, maxModulus)` colored by `Oklch` phase `arg(f(z))`.

     Figure: 3D Riemann modulus surface of `f(z) = z^2 - 1` colored by `Oklch` phase.

         toDraw (FontBook.default ())
           (single3d (withSizePt3d (400.0, 260.0)
             (withTitle3d "Complex surface $|z^2 - 1|$"
               (plot3d [
                 complexSurface3d ({
                   reRange = (~1.8, 1.8), imRange = (~1.8, 1.8),
                   grid = (12, 12), maxModulus = 4.0
                 }, fn z => Complex.sub (Complex.mul (z, z), Complex.one))
               ])))) *)
  val complexSurface3d : {
    reRange : real * real,
    imRange : real * real,
    grid : int * int,
    maxModulus : real
  } * (Complex.t -> Complex.t) -> layer3d

  (* `scatter3d pts` plots 3D scatter markers at each point in `pts` with per-point picking tags.

     Figure: 3D helical spiral point cloud rendered with depth-projected markers.

         let
           val pts = Vector.tabulate (60, fn i =>
             let val t = 0.25 * Real.fromInt i
             in Geom3d.pt3 (Math.cos t, Math.sin t, t * 0.2) end)
         in
           toDraw (FontBook.default ())
             (single3d (withSizePt3d (400.0, 260.0)
               (withTitle3d "3D spiral scatter" (plot3d [scatter3d pts]))))
         end *)
  val scatter3d : Geom3d.point3 vector -> layer3d

  (* `quiver3d (cfg, vf)` plots a 3D vector arrow field for `vf` over `#box cfg`.

     Figure: 3D swirling vector field over a cubic bounding box.

         toDraw (FontBook.default ())
           (single3d (withSizePt3d (400.0, 260.0)
             (withTitle3d "3D vector field"
               (plot3d [
                 quiver3d ({
                   box = {minX = ~1.5, maxX = 1.5, minY = ~1.5, maxY = 1.5,
                          minZ = 0.0, maxZ = 2.0},
                   grid = (4, 4, 3)
                 }, fn p => Geom3d.vec3 (~(#y p), #x p, 0.35))
               ])))) *)
  val quiver3d : {
    box : Geom3d.box3,
    grid : int * int * int
  } * (Geom3d.point3 -> Geom3d.vec3) -> layer3d

  (* `odeTrajectory3d (cfg, rhs)` integrates 3D ODE trajectories from `#initials cfg` via `Ode.solveIvp`.

     Figure: Lorenz strange attractor trajectory integrated via `Ode.solveIvp`.

         toDraw (FontBook.default ())
           (single3d (withSizePt3d (400.0, 260.0)
             (withTitle3d "Lorenz attractor"
               (plot3d [
                 odeTrajectory3d ({
                   initials = [Geom3d.pt3 (1.0, 1.0, 1.0)],
                   tSpan = (0.0, 20.0), odeOptions = Ode.defaultOptions
                 }, fn (_, p) =>
                   let val x = #x p val y = #y p val z = #z p
                   in Geom3d.vec3 (10.0 * (y - x), x * (28.0 - z) - y,
                                   x * y - (8.0 / 3.0) * z)
                   end)
               ])))) *)
  val odeTrajectory3d : {
    initials : Geom3d.point3 list,
    tSpan : real * real,
    odeOptions : Ode.options
  } * (real * Geom3d.point3 -> Geom3d.vec3) -> layer3d

  (* ---- R / ggplot2 Statistical Layers ---- *)

  (* `scatter pts` plots 2D data points `(x, y)` with markers and per-point hit-testing tags.

     Figure: Two-series 2D scatter plot with distinct point markers and an automatic legend.

         let
           fun gen (seed, cx, cy, n) =
             let
               fun loop (0, _, acc) = Vector.fromList (List.rev acc)
                 | loop (k, g, acc) =
                     let
                       val (u1, g1) = Random.real g
                       val (u2, g2) = Random.real g1
                       val r = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
                       val th = 6.283185 * u2
                     in
                       loop (k - 1, g2, (cx + 0.65 * r * Math.cos th, cy + 0.65 * r * Math.sin th) :: acc)
                     end
             in loop (n, Random.fromSeed seed, []) end
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Multi-series scatter plot"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (withLegend LegendTopLeft
                     (plot2d [
                       withLabel "Cluster A" (withMarker (MarkerCircle, 3.0) (scatter (gen (0w11, 1.5, 2.0, 35)))),
                       withLabel "Cluster B" (withMarker (MarkerTriangle, 3.3) (scatter (gen (0w17, 3.8, 3.6, 35))))
                     ])))))))
         end *)
  val scatter : (real * real) vector -> layer2d

  (* `bubble pts` plots 2D points `(x, y, size)` with area-scaled circular markers.

     Figure: Area-scaled bubble chart encoding a third quantitative dimension in marker area.

         let
           val pts = Vector.tabulate (24, fn i =>
             let
               val x = 0.4 + 0.35 * Real.fromInt i
               val y = 2.0 + 1.4 * Math.sin (0.65 * x) + 0.22 * x
               val sz = 1.0 + 4.0 * (0.5 + 0.5 * Math.cos (0.8 * x))
             in (x, y, sz) end)
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Area-scaled bubble chart"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [bubble pts]))))))
         end *)
  val bubble : (real * real * real) vector -> layer2d

  (* `line pts` plots connected 2D polylines through `(x, y)`, breaking at non-finite points.

     Figure: Multi-series connected polylines with a non-finite gap break and dashed reference curve.

         let
           val nan = 0.0 / 0.0
           val obs = Vector.tabulate (36, fn i =>
             let val x = 0.25 * Real.fromInt i
             in
               if i >= 16 andalso i <= 18 then (x, nan)
               else (x, Math.sin x + 0.12 * Math.cos (3.0 * x))
             end)
           val refCurve = Vector.tabulate (36, fn i =>
             let val x = 0.25 * Real.fromInt i
             in (x, 0.85 * Math.sin x) end)
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Polylines with finite-gap break"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     withLabel "Measured" (withMarker (MarkerCircle, 2.0) (line obs)),
                     withLabel "Model" (withDash [4.0, 3.0] (line refCurve))
                   ]))))))
         end *)
  val line : (real * real) vector -> layer2d

  (* `step pts` plots a post-step staircase polyline connecting `(x, y)` observations.

     Figure: Post-step staircase curve for discrete-time state transitions.

         let
           val pts = Vector.tabulate (18, fn i =>
             let val t = Real.fromInt i
             in (t, 1.5 + Math.sin (0.45 * t) + 0.08 * t) end)
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Post-step staircase curve"
                 (withXLabel "Step $k$" (withYLabel "Level"
                   (plot2d [withLineWidth 1.7 (step pts)]))))))
         end *)
  val step : (real * real) vector -> layer2d

  (* `ribbon rows` plots a shaded vertical band spanning `yLo` to `yHi` across `x`.

     Figure: Shaded vertical uncertainty band `[yLo, yHi]` enclosing a mean curve.

         let
           val xs = List.tabulate (41, fn i => 0.2 * Real.fromInt i)
           val band = Vector.fromList (List.map (fn x =>
             let
               val m = Math.sin x + 0.15 * x
               val w = 0.25 + 0.12 * Math.cos (0.5 * x)
             in {x = x, yLo = m - w, yHi = m + w} end) xs)
           val curve = Vector.fromList (List.map (fn x => (x, Math.sin x + 0.15 * x)) xs)
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Shaded uncertainty ribbon"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     withLabel "95\\% band" (ribbon band),
                     withLabel "Mean" (line curve)
                   ]))))))
         end *)
  val ribbon : {x : real, yLo : real, yHi : real} vector -> layer2d

  (* `errorBars rows` plots center markers with capped vertical intervals `[yLo, yHi]`.

     Figure: Experimental observations with capped vertical `[yLo, yHi]` error bars.

         let
           val rows = Vector.tabulate (12, fn i =>
             let
               val x = 0.5 + 0.6 * Real.fromInt i
               val y = 1.4 + 0.8 * Math.sin (0.65 * x)
               val e = 0.18 + 0.12 * Real.abs (Math.cos x)
             in {x = x, y = y, yLo = y - e, yHi = y + e} end)
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Capped vertical error bars"
                 (withXLabel "$x$" (withYLabel "Response"
                   (plot2d [errorBars rows]))))))
         end *)
  val errorBars : {x : real, y : real, yLo : real, yHi : real} vector -> layer2d

  (* `hline y` draws a horizontal reference line across the full plot width at `y` (see `abline` for a composite reference-annotation figure). *)
  val hline : real -> layer2d

  (* `vline x` draws a vertical reference line across the full plot height at `x` (see `abline` for a composite reference-annotation figure). *)
  val vline : real -> layer2d

  (* `abline cfg` draws a reference line `y = #intercept cfg + #slope cfg * x` across the plot width.

     Figure: Composite reference annotations combining `hline`, `vline`, `abline`, and `textAnnot` with inline LaTeX math.

         let
           val pts = Vector.tabulate (20, fn i =>
             let
               val x = 0.25 * Real.fromInt i
               val y = 0.5 + 0.85 * x + 0.35 * Math.sin (2.3 * x)
             in (x, y) end)
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Reference lines and text annotation"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     withLabel "Samples" (scatter pts),
                     withLabel "$y = 0.85x + 0.5$" (abline {intercept = 0.5, slope = 0.85}),
                     withColor (Color.fromRgb8 (140, 145, 155)) (hline 2.5),
                     withColor (Color.fromRgb8 (140, 145, 155)) (vline 2.4),
                     textAnnot {x = 0.3, y = 4.1, text = "$y = mx + b$"}
                   ]))))))
         end *)
  val abline : {intercept : real, slope : real} -> layer2d

  (* `textAnnot cfg` places prose or inline `$...$` LaTeX math `#text cfg` at data coordinate `(#x cfg, #y cfg)` (see `abline` for a composite figure). *)
  val textAnnot : {x : real, y : real, text : string} -> layer2d

  (* `histogram cfg xs` bins `xs` with `Stats.histogram` and plots count or density bars.

     Figure: Density-normalized histogram using the `FreedmanDiaconis` bin-width rule.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, z :: acc) end
           val xs = sample (100, Random.fromSeed 0w8, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Freedman-Diaconis density histogram"
                 (withXLabel "$x$" (withYLabel "Density"
                   (plot2d [histogram {bins = Stats.FreedmanDiaconis, density = true} xs]))))))
         end *)
  val histogram : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d

  (* `freqPoly cfg xs` plots a frequency polygon connecting the midpoints of `Stats.histogram` bins.

     Figure: Frequency polygon tracing bin midpoints over a faint reference histogram.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, z :: acc) end
           val xs = sample (90, Random.fromSeed 0w9, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Frequency polygon"
                 (withXLabel "$x$" (withYLabel "Density"
                   (plot2d [
                     withOpacity 0.28 (histogram {bins = Stats.Scott, density = true} xs),
                     withLabel "Freq. polygon" (freqPoly {bins = Stats.Scott, density = true} xs)
                   ]))))))
         end *)
  val freqPoly : {bins : Stats.bin_rule, density : bool} -> real vector -> layer2d

  (* `kde cfg xs` plots a 1D kernel density estimate computed via `Stats.kde1d`, optionally filled.

     Figure: Filled 1D kernel density estimate of a bimodal sample using `SheatherJones` bandwidth.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                   val mu = if k mod 2 = 0 then ~1.4 else 1.5
                 in sample (k - 1, g2, (mu + 0.65 * z) :: acc) end
           val xs = sample (80, Random.fromSeed 0w10, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "1D KDE (Sheather-Jones)"
                 (withXLabel "$x$" (withYLabel "Density"
                   (plot2d [kde {bandwidth = Stats.SheatherJones, filled = true} xs]))))))
         end *)
  val kde : {bandwidth : Stats.bw_rule, filled : bool} -> real vector -> layer2d

  (* `kde2dContour cfg (xs, ys)` computes a 2D KDE via `Stats.kde2d` and plots contours or filled bands.

     Figure: Filled 2D kernel density contours for a bimodal bivariate distribution.

         let
           fun sample (0, _, ax, ay) = (Vector.fromList ax, Vector.fromList ay)
             | sample (k, g, ax, ay) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val (u3, g3) = Random.real g2
                   val r = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
                   val th = 6.283185 * u2
                   val cx = if u3 < 0.5 then ~1.1 else 1.2
                   val cy = if u3 < 0.5 then ~0.8 else 1.0
                 in
                   sample (k - 1, g3, (cx + 0.65 * r * Math.cos th) :: ax,
                                      (cy + 0.65 * r * Math.sin th) :: ay)
                 end
           val xy = sample (80, Random.fromSeed 0w11, [], [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "2D bimodal KDE contours"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     kde2dContour {grid = (28, 28), levels = 7, filled = true} xy
                   ]))))))
         end *)
  val kde2dContour : {grid : int * int, levels : int, filled : bool} -> real vector * real vector -> layer2d

  (* `hexbin cfg pts` aggregates 2D points into hexagonal bins colored by bin count.

     Figure: Hexagonal-binned 2D density map of a correlated bivariate sample.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val (u3, g3) = Random.real g2
                   val z1 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                   val z2 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.sin (6.283185 * u2)
                   val x = z1 + 0.25 * (u3 - 0.5)
                   val y = 0.75 * z1 + 0.65 * z2
                 in sample (k - 1, g3, (x, y) :: acc) end
           val pts = sample (120, Random.fromSeed 0w12, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Hexbin 2D point density"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [hexbin {bins = 12} pts]))))))
         end *)
  val hexbin : {bins : int} -> (real * real) vector -> layer2d

  (* `boxplot cfg groups` draws Tukey boxplots (with optional 95% notches) for labeled groups.

     Figure: Grouped notched Tukey boxplots with 95% median confidence notches.

         let
           fun mk (seed, mu, sd) =
             let
               fun loop (0, _, acc) = Vector.fromList acc
                 | loop (k, g, acc) =
                     let
                       val (u1, g1) = Random.real g
                       val (u2, g2) = Random.real g1
                       val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                     in loop (k - 1, g2, (mu + sd * z) :: acc) end
             in loop (40, Random.fromSeed seed, []) end
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Notched Tukey boxplots"
                 (withYLabel "Score"
                   (plot2d [
                     boxplot {notched = true} [
                       ("Control", mk (0w13, 4.2, 0.7)),
                       ("Low",     mk (0w14, 5.4, 0.9)),
                       ("High",    mk (0w15, 6.8, 0.8))
                     ]
                   ])))))
         end *)
  val boxplot : {notched : bool} -> (string * real vector) list -> layer2d

  (* `violin cfg groups` draws mirrored 1D KDE violin distributions with optional inner boxplots.

     Figure: Mirrored KDE violin distributions with embedded inner boxplots.

         let
           fun mk (seed, mu, sd, split) =
             let
               fun loop (0, _, acc) = Vector.fromList acc
                 | loop (k, g, acc) =
                     let
                       val (u1, g1) = Random.real g
                       val (u2, g2) = Random.real g1
                       val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                       val shift = if split andalso k mod 2 = 0 then 1.3 else 0.0
                     in loop (k - 1, g2, (mu + shift + sd * z) :: acc) end
             in loop (45, Random.fromSeed seed, []) end
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Violin distributions with inner boxplots"
                 (withYLabel "Measurement"
                   (plot2d [
                     violin {showBoxplot = true} [
                       ("Group A", mk (0w16, 3.0, 0.55, false)),
                       ("Group B", mk (0w17, 2.7, 0.45, true)),
                       ("Group C", mk (0w18, 4.5, 0.70, false))
                     ]
                   ])))))
         end *)
  val violin : {showBoxplot : bool} -> (string * real vector) list -> layer2d

  (* `ridgeline cfg groups` draws vertically stacked overlapping density ridges for labeled groups.

     Figure: Vertically stacked overlapping density ridges across four seasonal groups.

         let
           fun mk (seed, mu, sd) =
             let
               fun loop (0, _, acc) = Vector.fromList acc
                 | loop (k, g, acc) =
                     let
                       val (u1, g1) = Random.real g
                       val (u2, g2) = Random.real g1
                       val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                     in loop (k - 1, g2, (mu + sd * z) :: acc) end
             in loop (45, Random.fromSeed seed, []) end
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Overlapping density ridgeline"
                 (withXLabel "Temperature ($^\\circ$C)"
                   (plot2d [
                     ridgeline {overlap = 0.55} [
                       ("Jan", mk (0w19, 4.0, 2.1)),
                       ("Apr", mk (0w20, 11.5, 2.4)),
                       ("Jul", mk (0w21, 21.0, 2.0)),
                       ("Oct", mk (0w22, 13.0, 2.3))
                     ]
                   ])))))
         end *)
  val ridgeline : {overlap : real} -> (string * real vector) list -> layer2d

  (* `stripJitter cfg groups` draws deterministically jittered 1D strip points per labeled group.

     Figure: Deterministically jittered categorical strip plot (`seed = 42`).

         let
           fun mk (seed, mu, sd) =
             let
               fun loop (0, _, acc) = Vector.fromList acc
                 | loop (k, g, acc) =
                     let
                       val (u1, g1) = Random.real g
                       val (u2, g2) = Random.real g1
                       val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                     in loop (k - 1, g2, (mu + sd * z) :: acc) end
             in loop (24, Random.fromSeed seed, []) end
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Jittered strip plot"
                 (withYLabel "Latency (ms)"
                   (plot2d [
                     stripJitter {seed = 42} [
                       ("Baseline", mk (0w23, 12.0, 1.4)),
                       ("Cached",   mk (0w24, 8.2,  1.1)),
                       ("Batched",  mk (0w25, 5.4,  0.9))
                     ]
                   ])))))
         end *)
  val stripJitter : {seed : int} -> (string * real vector) list -> layer2d

  (* `bar items` draws vertical categorical bars for `(category, value)` pairs with hit tags.

     Figure: Vertical categorical bar chart of quarterly throughput.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Categorical bar chart"
               (withYLabel "Throughput"
                 (plot2d [
                   bar [("Q1", 42.0), ("Q2", 58.0), ("Q3", 51.0), ("Q4", 73.0)]
                 ]))))) *)
  val bar : (string * real) list -> layer2d

  (* `groupedBar groups` draws side-by-side multi-series bars per category with legend entries.

     Figure: Side-by-side multi-series grouped bar chart with legend.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Grouped bar chart"
               (withYLabel "Revenue"
                 (withLegend LegendTopLeft
                   (plot2d [
                     groupedBar [
                       ("Q1", [("North", 34.0), ("South", 28.0)]),
                       ("Q2", [("North", 45.0), ("South", 39.0)]),
                       ("Q3", [("North", 41.0), ("South", 48.0)])
                     ]
                   ])))))) *)
  val groupedBar : (string * (string * real) list) list -> layer2d

  (* `stackedBar groups` draws vertically stacked multi-series bars per category with legend entries.

     Figure: Vertically stacked multi-series bar chart with legend.

         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Stacked bar chart"
               (withYLabel "Cost (k\\$)"
                 (withLegend LegendTopLeft
                   (plot2d [
                     stackedBar [
                       ("2023", [("Compute", 28.0), ("Storage", 16.0), ("Net", 10.0)]),
                       ("2024", [("Compute", 38.0), ("Storage", 21.0), ("Net", 14.0)]),
                       ("2025", [("Compute", 49.0), ("Storage", 27.0), ("Net", 17.0)])
                     ]
                   ])))))) *)
  val stackedBar : (string * (string * real) list) list -> layer2d

  (* `ecdf cfg xs` plots the empirical CDF step curve with optional 95% DKW simultaneous band.

     Figure: Empirical cumulative distribution function with 95% DKW simultaneous confidence band.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, z :: acc) end
           val xs = sample (45, Random.fromSeed 0w26, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "ECDF with 95\\% DKW band"
                 (withXLabel "$x$" (withYLabel "$\\hat{F}_n(x)$"
                   (plot2d [ecdf {showConfidence95 = true} xs]))))))
         end *)
  val ecdf : {showConfidence95 : bool} -> real vector -> layer2d

  (* `qqNorm cfg xs` plots a normal Q-Q diagram with quartile reference line and optional 95% envelope.

     Figure: Normal Q-Q plot with quartile reference line and 95% pointwise confidence envelope.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, (1.5 + 0.9 * z) :: acc) end
           val xs = sample (45, Random.fromSeed 0w27, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Normal Q-Q plot"
                 (withXLabel "Theoretical quantiles" (withYLabel "Sample quantiles"
                   (plot2d [qqNorm {showEnvelope95 = true} xs]))))))
         end *)
  val qqNorm : {showEnvelope95 : bool} -> real vector -> layer2d

  (* `qqDist dist xs` plots a Q-Q diagram comparing sample `xs` against continuous distribution `dist`.

     Figure: Exponential(`rate = 1.5`) Q-Q plot comparing sample quantiles against `Dist.Exponential`.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let val (u, g1) = Random.real g
                 in sample (k - 1, g1, (~(Math.ln (Real.max (1.0e~12, u))) / 1.5) :: acc) end
           val xs = sample (45, Random.fromSeed 0w28, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Exponential Q-Q plot"
                 (withXLabel "Exponential(1.5) quantiles" (withYLabel "Sample quantiles"
                   (plot2d [qqDist (Dist.Exponential {rate = 1.5}) xs]))))))
         end *)
  val qqDist : Dist.t -> real vector -> layer2d

  (* `smoothOls cfg pts` fits `Stats.ols` and draws the regression line with optional 95% confidence band.

     Figure: Ordinary least-squares regression line with 95% confidence interval band over scattered points.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val x = 0.2 * Real.fromInt k
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, (x, 1.0 + 0.75 * x + 0.65 * z) :: acc) end
           val pts = sample (40, Random.fromSeed 0w29, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "OLS regression with 95\\% CI"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     withLabel "Data" (scatter pts),
                     withLabel "OLS fit" (smoothOls {showCi95 = true} pts)
                   ]))))))
         end *)
  val smoothOls : {showCi95 : bool} -> (real * real) vector -> layer2d

  (* `smoothPoly cfg pts` fits `Stats.polyFit` of `#degree cfg` with optional 95% confidence band.

     Figure: Cubic polynomial regression (`degree = 3`) with 95% confidence band.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val x = ~2.0 + 0.09 * Real.fromInt k
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, (x, 0.4 * x * x * x - 1.1 * x + 0.45 * z) :: acc) end
           val pts = sample (45, Random.fromSeed 0w30, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Cubic polynomial regression ($d = 3$)"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     withLabel "Data" (scatter pts),
                     withLabel "Cubic fit" (smoothPoly {degree = 3, showCi95 = true} pts)
                   ]))))))
         end *)
  val smoothPoly : {degree : int, showCi95 : bool} -> (real * real) vector -> layer2d

  (* `smoothLoess cfg pts` fits Cleveland `Stats.loess` with optional pointwise 95% confidence band.

     Figure: Cleveland `LOESS` local regression curve with pointwise 95% confidence band.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val x = 0.14 * Real.fromInt k
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                 in sample (k - 1, g2, (x, Math.sin x + 0.22 * z) :: acc) end
           val pts = sample (50, Random.fromSeed 0w31, [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Cleveland LOESS smoothing"
                 (withXLabel "$x$" (withYLabel "$y$"
                   (plot2d [
                     withLabel "Data" (scatter pts),
                     withLabel "LOESS" (smoothLoess {span = 0.5, degree = 2, showCi95 = true} pts)
                   ]))))))
         end *)
  val smoothLoess : {span : real, degree : int, showCi95 : bool} -> (real * real) vector -> layer2d

  (* `heatmap cfg mat` plots a labeled 2D matrix heatmap with colorbar and optional value annotations.

     Figure: Labeled 4x4 matrix heatmap with colorbar and cell value annotations.

         let
           val labs = Vector.fromList ["A", "B", "C", "D"]
           val mat = Vector.fromList [
             Vector.fromList [0.12, 0.45, 0.78, 0.31],
             Vector.fromList [0.64, 0.91, 0.28, 0.53],
             Vector.fromList [0.35, 0.22, 0.84, 0.72],
             Vector.fromList [0.89, 0.41, 0.15, 0.62]
           ]
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Annotated matrix heatmap"
                 (plot2d [
                   heatmap {xLabels = labs, yLabels = labs, annotate = true} mat
                 ]))))
         end *)
  val heatmap : {xLabels : string vector, yLabels : string vector, annotate : bool} -> real vector vector -> layer2d

  (* `corrMatrix cfg series` computes pairwise Pearson correlations and plots a diverging `[-1, 1]` heatmap.

     Figure: Pairwise Pearson correlation matrix on a diverging `[-1, 1]` cool-warm colormap.

         let
           fun gen (0, _, a1, a2, a3, a4) =
                 Vector.fromList [Vector.fromList a1, Vector.fromList a2, Vector.fromList a3, Vector.fromList a4]
             | gen (k, g, a1, a2, a3, a4) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val (u3, g3) = Random.real g2
                   val z1 = u1 - 0.5
                   val z2 = 0.8 * z1 + 0.3 * (u2 - 0.5)
                   val z3 = ~0.7 * z1 + 0.4 * (u3 - 0.5)
                   val z4 = u2 - u3
                 in gen (k - 1, g3, z1 :: a1, z2 :: a2, z3 :: a3, z4 :: a4) end
           val series = gen (40, Random.fromSeed 0w32, [], [], [], [])
         in
           toDraw (FontBook.default ())
             (single (withSizePt (360.0, 240.0)
               (withTitle "Pearson correlation matrix"
                 (plot2d [
                   corrMatrix {names = Vector.fromList ["X1", "X2", "X3", "X4"], annotate = true} series
                 ]))))
         end *)
  val corrMatrix : {names : string vector, annotate : bool} -> real vector vector -> layer2d

  (* ---- Composable Layer Modifiers ---- *)

  (* `withLabel lbl layer` assigns legend and picking series label `lbl` to 2D `layer`. *)
  val withLabel : string -> layer2d -> layer2d

  (* `withColor col layer` sets the primary stroke or marker color of 2D `layer`. *)
  val withColor : Color.t -> layer2d -> layer2d

  (* `withFillColor col layer` sets the interior fill color of 2D `layer`. *)
  val withFillColor : Color.t -> layer2d -> layer2d

  (* `withLineWidth w layer` sets the stroke width in points of 2D `layer`. *)
  val withLineWidth : real -> layer2d -> layer2d

  (* `withDash pat layer` sets the dash length pattern in points of 2D `layer`. *)
  val withDash : real list -> layer2d -> layer2d

  (* `withOpacity alpha layer` sets the opacity multiplier in `[0, 1]` of 2D `layer`. *)
  val withOpacity : real -> layer2d -> layer2d

  (* `withMarker (mk, radiusPt) layer` sets marker shape `mk` and radius `radiusPt` on 2D `layer`. *)
  val withMarker : marker * real -> layer2d -> layer2d

  (* `withColormap cmap layer` overrides the continuous colormap stops on 2D `layer`. *)
  val withColormap : (real * Color.t) list -> layer2d -> layer2d

  (* `withLabel3d lbl layer` assigns series label `lbl` to 3D `layer`. *)
  val withLabel3d : string -> layer3d -> layer3d

  (* `withColor3d col layer` sets the primary color of 3D `layer`. *)
  val withColor3d : Color.t -> layer3d -> layer3d

  (* `withColormap3d cmap layer` overrides the surface colormap stops on 3D `layer`. *)
  val withColormap3d : (real * Color.t) list -> layer3d -> layer3d

  (* `withOpacity3d alpha layer` sets the surface or curve opacity in `[0, 1]` of 3D `layer`. *)
  val withOpacity3d : real -> layer3d -> layer3d

  (* ---- Plot Builders & Multi-Panel Composition ---- *)

  (* `plot2d layers` creates a 2D plot configured with `PlotTheme.publication` and `layers`. *)
  val plot2d : layer2d list -> plot2d

  (* `plot3d layers` creates a 3D plot configured with `PlotTheme.publication`, orbit camera, and `layers`. *)
  val plot3d : layer3d list -> plot3d

  (* `withTitle txt p` sets the main title (supporting inline `$...$` LaTeX math) of `p`. *)
  val withTitle : string -> plot2d -> plot2d

  (* `withSubtitle txt p` sets the subtitle below the main title of `p`. *)
  val withSubtitle : string -> plot2d -> plot2d

  (* `withXLabel txt p` sets the horizontal axis label of `p`. *)
  val withXLabel : string -> plot2d -> plot2d

  (* `withYLabel txt p` sets the vertical axis label of `p`. *)
  val withYLabel : string -> plot2d -> plot2d

  (* `withXLim (lo, hi) p` locks the explicit X data limits of `p` to `[lo, hi]`. *)
  val withXLim : real * real -> plot2d -> plot2d

  (* `withYLim (lo, hi) p` locks the explicit Y data limits of `p` to `[lo, hi]`. *)
  val withYLim : real * real -> plot2d -> plot2d

  (* `withXScale sc p` sets the continuous horizontal axis scale of `p`. *)
  val withXScale : VizScale.continuous -> plot2d -> plot2d

  (* `withYScale sc p` sets the continuous vertical axis scale of `p`. *)
  val withYScale : VizScale.continuous -> plot2d -> plot2d

  (* `withXTicks ticksOpt p` overrides the horizontal axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`. *)
  val withXTicks : VizScale.tick list option -> plot2d -> plot2d

  (* `withYTicks ticksOpt p` overrides the vertical axis ticks of `p` with `ticks` when `SOME ticks`, or restores automatic ticks when `NONE`. *)
  val withYTicks : VizScale.tick list option -> plot2d -> plot2d

  (* `withAspectEqual flag p` enforces equal data-unit aspect ratio along X and Y when `flag` is `true`. *)
  val withAspectEqual : bool -> plot2d -> plot2d

  (* `withLegend pos p` sets legend placement `pos` on `p`. *)
  val withLegend : legend_pos -> plot2d -> plot2d

  (* `withTheme th p` applies visual theme `th` to `p`. *)
  val withTheme : PlotTheme.t -> plot2d -> plot2d

  (* `withSizePt (w, h) p` sets the canvas size of `p` in typographic points. *)
  val withSizePt : real * real -> plot2d -> plot2d

  (* `withTitle3d txt p` sets the main title of 3D plot `p`. *)
  val withTitle3d : string -> plot3d -> plot3d

  (* `withSubtitle3d txt p` sets the subtitle below the main title of 3D plot `p`. *)
  val withSubtitle3d : string -> plot3d -> plot3d

  (* `withAxisLabels3d (xl, yl, zl) p` sets the X, Y, and Z axis labels of 3D plot `p`. *)
  val withAxisLabels3d : string * string * string -> plot3d -> plot3d

  (* `withXLim3d (lo, hi) p` locks the explicit X data limits of 3D plot `p` to `[lo, hi]`. *)
  val withXLim3d : real * real -> plot3d -> plot3d

  (* `withYLim3d (lo, hi) p` locks the explicit Y data limits of 3D plot `p` to `[lo, hi]`. *)
  val withYLim3d : real * real -> plot3d -> plot3d

  (* `withZLim3d (lo, hi) p` locks the explicit Z data limits of 3D plot `p` to `[lo, hi]`. *)
  val withZLim3d : real * real -> plot3d -> plot3d

  (* `withCamera3d cfg p` configures the spherical orbit camera of 3D plot `p`. *)
  val withCamera3d : {azimuthDeg : real, elevationDeg : real, distance : real} -> plot3d -> plot3d

  (* `withHsr3d mode p` selects the hidden-surface removal mode (`BspExactVector` or `DepthSortPainter`) for `p`. *)
  val withHsr3d : Draw3d.hsr_mode -> plot3d -> plot3d

  (* `withLegend3d pos p` sets legend placement `pos` on 3D plot `p`. *)
  val withLegend3d : legend_pos -> plot3d -> plot3d

  (* `withTheme3d th p` applies visual theme `th` to 3D plot `p`. *)
  val withTheme3d : PlotTheme.t -> plot3d -> plot3d

  (* `withSizePt3d (w, h) p` sets the canvas size of 3D plot `p` in typographic points. *)
  val withSizePt3d : real * real -> plot3d -> plot3d

  (* `toPanel p` wraps 2D plot `p` as a `VizFigure.panel` for heterogeneous multi-panel composition. *)
  val toPanel : plot2d -> VizFigure.panel

  (* `toPanel3d p` wraps 3D plot `p` as a `VizFigure.panel` for heterogeneous multi-panel composition. *)
  val toPanel3d : plot3d -> VizFigure.panel

  (* `single p` lifts a single 2D plot into a `figure`. *)
  val single : plot2d -> figure

  (* `single3d p` lifts a single 3D plot into a `figure`. *)
  val single3d : plot3d -> figure

  (* `grid cfg figs` arranges `figs` row-major in a `#rows cfg` by `#cols cfg` grid separated by `#gapPt cfg`.

     Figure: 2x2 multi-panel grid combining function curves, bar chart, and density panels.

         let
           val p1 = withSizePt (210.0, 150.0) (withTitle "Sine" (plot2d [fun2d Math.sin]))
           val p2 = withSizePt (210.0, 150.0) (withTitle "Cosine" (plot2d [fun2d Math.cos]))
           val p3 = withSizePt (210.0, 150.0) (withTitle "Growth" (plot2d [bar [("A", 2.0), ("B", 4.5), ("C", 3.2)]]))
           val p4 = withSizePt (210.0, 150.0) (withTitle "Rose" (withAspectEqual true
             (plot2d [polar2d ((0.0, 6.283185), fn t => Math.cos (2.0 * t))])))
         in
           toDraw (FontBook.default ())
             (grid {rows = 2, cols = 2, gapPt = 8.0} [single p1, single p2, single p3, single p4])
         end *)
  val grid : {rows : int, cols : int, gapPt : real} -> figure list -> figure

  (* `row gapPt figs` arranges `figs` horizontally in a single row separated by `gapPt` (see `grid` for multi-panel layout). *)
  val row : real -> figure list -> figure

  (* `col gapPt figs` arranges `figs` vertically in a single column separated by `gapPt` (see `grid` for multi-panel layout). *)
  val col : real -> figure list -> figure

  (* `pairs cfg series` builds a `p`-by-`p` scatter and marginal density matrix for variable vectors `series`.

     Figure: 3x3 scatter and marginal density matrix across three correlated variables.

         let
           fun gen (0, _, ax, ay, az) =
                 Vector.fromList [Vector.fromList ax, Vector.fromList ay, Vector.fromList az]
             | gen (k, g, ax, ay, az) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val (u3, g3) = Random.real g2
                   val x = u1 - 0.5
                   val y = 0.7 * x + 0.35 * (u2 - 0.5)
                   val z = ~0.5 * x + 0.5 * (u3 - 0.5)
                 in gen (k - 1, g3, x :: ax, y :: ay, z :: az) end
           val series = gen (35, Random.fromSeed 0w33, [], [], [])
         in
           toDraw (FontBook.default ())
             (pairs {names = Vector.fromList ["X", "Y", "Z"], theme = PlotTheme.publication} series)
         end *)
  val pairs : {names : string vector, theme : PlotTheme.t} -> real vector vector -> figure

  (* `jointPlot cfg pts` builds a main 2D scatter-and-smooth panel aligned with top and right marginal distributions.

     Figure: Joint scatter-and-OLS panel aligned with top and right marginal histograms and KDEs.

         let
           fun sample (0, _, acc) = Vector.fromList acc
             | sample (k, g, acc) =
                 let
                   val (u1, g1) = Random.real g
                   val (u2, g2) = Random.real g1
                   val (u3, g3) = Random.real g2
                   val z1 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.cos (6.283185 * u2)
                   val z2 = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1))) * Math.sin (6.283185 * u2)
                   val z3 = u3 - 0.5
                 in sample (k - 1, g3, (z1, 0.7 * z1 + 0.55 * z2 + 0.3 * z3) :: acc) end
           val pts = sample (60, Random.fromSeed 0w34, [])
         in
           toDraw (FontBook.default ())
             (jointPlot {
               title = SOME "Joint scatter and marginal densities",
               xLabel = "$x$", yLabel = "$y$", theme = PlotTheme.publication
             } pts)
         end *)
  val jointPlot : {title : string option, xLabel : string, yLabel : string, theme : PlotTheme.t} -> (real * real) vector -> figure

  (* ---- Compiled Interactive ViewModel & Pure Native Output ---- *)

  (* Resolved 2D panel viewport and invertible data/screen coordinate mappings. *)
  type panel2d_view = {
    panelId : int,
    screenRectPt : Geom2d.box,
    xScale : VizScale.continuous,
    yScale : VizScale.continuous,
    xLim : real * real,
    yLim : real * real,
    dataToScreen : real * real -> Geom2d.point,
    screenToData : Geom2d.point -> (real * real) option
  }

  (* Resolved 3D panel viewport, orbit camera, and world-space data bounding box. *)
  type panel3d_view = {
    panelId : int,
    screenRectPt : Geom2d.box,
    camera : Geom3d.camera,
    dataBox : Geom3d.box3
  }

  (* Semantic target identified by geometric picking in `hitTestFigure`. *)
  datatype hit_target =
      HitPoint2d of {panelId : int, series : string, index : int, x : real, y : real} (* Individual 2D scatter, bubble, error-bar, strip, or Q-Q data point. *)
    | HitCurve2d of {panelId : int, series : string} (* Continuous 2D function, line, step, KDE, ECDF, or regression curve. *)
    | HitBar of {panelId : int, series : string, category : string, value : real} (* Individual bar or histogram bin with category and value. *)
    | HitBoxplot of {panelId : int, category : string, stats : Stats.boxplot_stats} (* Tukey boxplot group carrying computed quartile and whisker statistics. *)
    | HitLegendItem of {panelId : int, series : string} (* Interactive legend row corresponding to a labeled series. *)
    | HitPoint3d of {panelId : int, series : string, index : int, point : Geom3d.point3} (* Individual 3D scatter point with world coordinates. *)
    | HitSurface3d of {panelId : int, series : string} (* 3D explicit, parametric, or complex surface mesh. *)

  (* Compiled figure combining the rendered 2D `Draw.scene`, panel coordinate views, and picking table. *)
  type compiled_figure = {
    scene : Draw.scene,
    panels2d : panel2d_view vector,
    panels3d : panel3d_view vector,
    hits : (int * hit_target) vector
  }

  (* `compile book fig` resolves domains, samples functions, lays out all panels, and builds a `compiled_figure`.

     Example: `let val cf = compile (FontBook.default ()) (single (plot2d [scatter (Vector.fromList [(0.0, 0.0), (1.0, 1.0)])])) in Vector.length (#panels2d cf) = 1 end` *)
  val compile : FontBook.t -> figure -> compiled_figure

  (* `hitTestFigure (cf, pt, tolPt)` returns semantic `hit_target`s hit at screen point `pt` within `tolPt`, topmost first. *)
  val hitTestFigure : compiled_figure * Geom2d.point * real -> hit_target list

  (* `toDraw book fig` compiles `fig` and returns its pure native `Draw.scene`. *)
  val toDraw : FontBook.t -> figure -> Draw.scene

  (* `toImage (book, cfg) fig` compiles `fig` and rasterizes it at `#dpi cfg` into a pure native `Image.t`. *)
  val toImage : FontBook.t * {dpi : real} -> figure -> Image.t
end
