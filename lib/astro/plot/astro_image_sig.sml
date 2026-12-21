(* Scientific FITS-to-`Image.t` intensity intervals, non-linear astronomical
   stretches, colormap rendering, and Lupton et al. (2004) RGB composites.

   Supports `ZScale`, percentile, and min-max intervals alongside `Asinh`,
   `Log`, `Sqrt`, `Squared`, `Sinh`, `Power`, and histogram-equalized
   stretches.

   Area: Science and engineering *)
signature ASTRO_IMAGE =
sig
  (* ---- Types ---- *)

  (* Intensity display interval `[vmin, vmax]` estimator. *)
  datatype interval =
      MinMax
    | Percentile of real          (* Symmetric percentage of central pixels (e.g. `99.5`). *)
    | AsymmetricPercentile of {lowPct : real, highPct : real}
    | ZScale of {contrast : real, nSamples : int} (* Classic IRAF ZScale robust linear-fit interval (`contrast = 0.25`). *)
    | Manual of {vmin : real, vmax : real}

  (* Non-linear intensity transfer function mapping normalized `[0, 1]` -> `[0, 1]`. *)
  datatype stretch =
      Linear
    | Sqrt
    | Squared
    | Log of {a : real}           (* `log(a * x + 1) / log(a + 1)`, default `a = 1000.0`. *)
    | Asinh of {a : real}         (* `asinh(x / a) / asinh(1 / a)`, default `a = 0.1`. *)
    | Sinh of {a : real}
    | Power of {exponent : real}
    | HistEq of {bins : int}      (* Histogram equalization over `bins` quantile buckets. *)

  (* Configuration for single-band FITS 2D array -> `Image.t` rendering. *)
  type render_config = {
    interval : interval,
    stretch : stretch,
    palette : (real * Color.t) list, (* Stop list (e.g. `ColorPalette.viridis`, `ColorPalette.magma`, or grayscale). *)
    invertPalette : bool,
    nanColor : Color.t,
    flipY : bool                  (* Flip FITS bottom-up row 0 to standard top-down raster image (`default: true`). *)
  }

  (* Configuration for Lupton et al. (2004) RGB 3-band color compositing. *)
  type lupton_config = {
    minimum : real * real * real, (* Per-channel sky pedestal `(minR, minG, minB)`. *)
    stretch : real,               (* Linear scale `stretch` (default `5.0`). *)
    q : real,                     (* Asinh softening parameter `Q` (default `8.0`). *)
    flipY : bool
  }

  (* ---- Functions ---- *)

  (* Default grayscale/asinh/ZScale rendering config using `ColorPalette.magma`. *)
  val defaultRenderConfig : render_config

  (* Simple linear `[black -> white]` grayscale colormap stops. *)
  val grayscalePalette : (real * Color.t) list

  (* `computeInterval (iv, arr)` computes intensity bounds `{vmin, vmax}` for 2D `FitsArray.t` `arr`. *)
  val computeInterval : interval * FitsArray.t -> {vmin : real, vmax : real}

  (* `toImage cfg arr` renders a 2D `FitsArray.t` into an `Rgb8` `Image.t` applying `#interval cfg`, `#stretch cfg`, and `#palette cfg`. *)
  val toImage : render_config -> FitsArray.t -> Image.t

  (* `luptonRgb cfg {red, green, blue}` combines three co-aligned 2D FITS arrays into a hue-preserving Lupton (2004) `Rgb8` `Image.t`. *)
  val luptonRgb : lupton_config -> {
    red : FitsArray.t,
    green : FitsArray.t,
    blue : FitsArray.t
  } -> Image.t
end
