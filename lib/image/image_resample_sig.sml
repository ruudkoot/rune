(* High-quality raster image resampling (`lib/image`), symmetric with
   `AudioResample` in `lib/audio`.

   Performs separable two-pass filtering in linear light
   with premultiplied alpha so dark halos never bleed across transparent edges.

   Area: Graphics *)
signature IMAGE_RESAMPLE =
sig
  (* Resampling reconstruction kernel. *)
  datatype filter =
      Nearest
    | Box
    | Bilinear
    | BicubicCatmullRom
    | MitchellNetravali
    | Lanczos3

  (* Resampling options controlling filter kernel, alpha handling, and linear-light processing. *)
  type options = {
    filter : filter,
    linearLight : bool,
    premultiplyAlpha : bool
  }

  (* Default high-quality resampling options (`Lanczos3`, linear light, premultiplied alpha). *)
  val defaultOptions : options

  (* `resize {width, height} img` resizes `img` to `width x height` using `defaultOptions`.

     Raises `ImageError` (`InvalidDimensions`) if `width <= 0` or `height <= 0`. *)
  val resize : {width : int, height : int} -> Image.t -> Image.t

  (* `resizeWith opts {width, height} img` resizes `img` under `opts`. *)
  val resizeWith : options -> {width : int, height : int} -> Image.t -> Image.t
end
