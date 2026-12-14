(* Perceptual color interpolation, piecewise multi-stop color ramps, and
   curated colorblind-safe and perceptually uniform scientific palettes.

   `mix`, `ramp`, and `sample` interpolate in `InterpOklab`, `InterpOklch`
   (shortest-arc hue with achromatic endpoint handling), `InterpLinearRgb`, or
   `InterpSrgb`. Categorical palettes (`okabeIto`, `tableau10`) are vectors;
   continuous colormaps (`viridis`, `cividis`, `magma`, `plasma`, `coolwarm`)
   are normalized `[0, 1]` stop lists.

   Area: Graphics *)
signature COLOR_PALETTE =
sig
  (* ---- Interpolation spaces ---- *)

  (* Color space in which `mix`, `ramp`, and `sample` interpolate channels. *)
  datatype interp_space =
      InterpOklab     (* Cartesian perceptual Oklab space. *)
    | InterpOklch     (* Polar Oklch with shortest-arc hue interpolation. *)
    | InterpLinearRgb (* Linear-light sRGB space (SVG color-interpolation linearRGB). *)
    | InterpSrgb      (* Gamma-encoded sRGB space. *)

  (* ---- Mixing and ramps ---- *)

  (* `mix space t (c1, c2)` interpolates between `c1` (`t <= 0`) and `c2`
     (`t >= 1`) in `space`.

     In `InterpOklch`, hue follows the shortest arc across 0/360 degrees; if
     one endpoint is achromatic (`c < 1e~6`), it inherits the other endpoint's
     hue.

     Example: `Color.approxEqual 1e~6 (mix InterpOklab 0.0 (Color.black, Color.white), Color.black)` *)
  val mix : interp_space -> real -> Color.t * Color.t -> Color.t

  (* `ramp space stops t` evaluates a piecewise-interpolated color ramp at `t`
     using `space`.

     Stops are sorted by position ascending; `t` below the first stop returns
     the first color, `t` above the last returns the last color, and an empty
     stop list returns `Color.black`.

     Example: `Color.approxEqual 1e~6 (ramp InterpSrgb [(0.0, Color.black), (1.0, Color.white)] 1.0, Color.white)` *)
  val ramp : interp_space -> (real * Color.t) list -> real -> Color.t

  (* `sample space stops n` draws `n` evenly spaced colors along `stops` over
     `[0, 1]`.

     Returns `[]` when `n <= 0`, `[ramp space stops 0.5]` when `n = 1`, and
     positions `i / (n - 1)` for `i = 0 .. n - 1` when `n >= 2`.

     Example: `List.length (sample InterpOklab viridis 5) = 5` *)
  val sample : interp_space -> (real * Color.t) list -> int -> Color.t list

  (* ---- Curated publication palettes ---- *)

  (* Okabe and Ito's 8-color colorblind-safe categorical palette: orange, sky
     blue, bluish green, yellow, blue, vermilion, reddish purple, and black.

     Example: `Vector.length okabeIto = 8` *)
  val okabeIto : Color.t vector

  (* Tableau 10 categorical palette of 10 perceptually distinct series colors.

     Example: `Vector.length tableau10 = 10` *)
  val tableau10 : Color.t vector

  (* Viridis perceptually uniform sequential colormap (dark purple through
     teal to bright yellow), 11 normalized stops over `[0, 1]`.

     Example: `List.length viridis = 11` *)
  val viridis : (real * Color.t) list

  (* Cividis CVD-safe perceptually uniform sequential colormap (deep blue to
     yellow), 11 normalized stops over `[0, 1]`.

     Example: `List.length cividis = 11` *)
  val cividis : (real * Color.t) list

  (* Magma perceptually uniform sequential colormap (near-black through purple
     and orange to pale yellow), 11 normalized stops over `[0, 1]`.

     Example: `List.length magma = 11` *)
  val magma : (real * Color.t) list

  (* Plasma perceptually uniform sequential colormap (deep indigo through
     magenta and orange to yellow), 11 normalized stops over `[0, 1]`.

     Example: `List.length plasma = 11` *)
  val plasma : (real * Color.t) list

  (* Moreland's cool-warm perceptually balanced diverging colormap (cool blue
     through neutral light gray at `0.5` to warm red), 11 stops over `[0, 1]`.

     Example: `List.length coolwarm = 11` *)
  val coolwarm : (real * Color.t) list
end
