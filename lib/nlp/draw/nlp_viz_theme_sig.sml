(* Curated NLP and speech visualization themes for UPOS tags, NER labels,
   subword bands, dependency arcs, and acoustic spectrogram colormaps.

   Area: Machine learning, NLP, and vision

   See also: `VIZ_THEME`, `COLOR_PALETTE` *)
signature NLP_VIZ_THEME =
sig
  (* ---- Types ---- *)

  (* Visual theme extending `VizTheme.t` with NLP and speech color palettes. *)
  type t = {
    name : string,                             (* Theme preset identifier. *)
    base : VizTheme.t,                         (* Underlying `VizTheme.t` surface, typography, and border settings. *)
    uposPalette : (string * Color.t) list,     (* Mapping from Universal Dependencies UPOS tags to badge colors. *)
    nerPalette : (string * Color.t) list,      (* Mapping from NER entity labels to highlight colors. *)
    subwordPalette : Color.t vector,           (* Cyclic color vector for subword boundary chips. *)
    defaultTagColor : Color.t,                 (* Fallback badge color for unknown POS/NER tags. *)
    arcStroke : Color.t,                       (* Primary stroke color for dependency parse arcs. *)
    rootStroke : Color.t,                      (* Accent stroke color for ROOT dependency arrows. *)
    arcLabelFill : Color.t,                    (* Background fill color for dependency relation labels. *)
    arcLabelText : Color.t,                    (* Text color for dependency relation labels. *)
    tokenFill : Color.t,                       (* Card/pill background fill for token boxes. *)
    tokenBorder : Color.t,                     (* Outline stroke for token boxes and constituency nodes. *)
    spectrogramCmap : (real * Color.t) list,   (* Normalized `[0, 1]` colormap stops for log-Mel spectrograms. *)
    waveformColor : Color.t,                   (* Primary stroke/envelope color for speech waveforms. *)
    f0Color : Color.t,                         (* High-contrast stroke color for overlaid YIN F0 contours. *)
    f0HaloColor : Color.t,                     (* Contrasting halo color behind F0 contours over spectrograms. *)
    vadFill : Color.t,                         (* Translucent fill color for detected VAD speech intervals. *)
    vadBorder : Color.t,                       (* Border color for VAD interval boundaries. *)
    tierBg : Color.t,                          (* Background fill for word and phoneme alignment tiers. *)
    tierBorder : Color.t                       (* Separator border color between Praat-style speech tiers. *)
  }

  (* ---- Curated theme presets ---- *)

  (* Clean light publication theme using `VizTheme.publication` and Magma spectrograms.

     Example: `#name NlpVizTheme.light = "light" andalso Color.luminance (#background (#base NlpVizTheme.light)) > 0.9` *)
  val light : t

  (* High-contrast dark-mode theme using `VizTheme.dark` and Plasma spectrograms.

     Example: `#name NlpVizTheme.dark = "dark" andalso Color.luminance (#background (#base NlpVizTheme.dark)) < 0.1` *)
  val dark : t

  (* Print-safe grayscale theme relying on luminance steps and crisp borders.

     Example: `#name NlpVizTheme.monochrome = "monochrome" andalso Vector.length (#subwordPalette NlpVizTheme.monochrome) >= 4` *)
  val monochrome : t

  (* Strictly colorblind-safe Okabe-Ito and Cividis theme for accessible publishing.

     Example: `#name NlpVizTheme.colorblindSafe = "colorblindSafe" andalso List.length (#spectrogramCmap NlpVizTheme.colorblindSafe) = 11` *)
  val colorblindSafe : t

  (* List of all four curated `NlpVizTheme` presets in canonical order.

     Example: `List.length NlpVizTheme.allPresets = 4` *)
  val allPresets : t list

  (* ---- Palette lookup and color utilities ---- *)

  (* `uposColor theme tag` resolves a badge color for Universal POS tag `tag` in `theme`.

     Normalizes ASCII case and falls back deterministically for custom tags.

     Example: `Color.alpha (NlpVizTheme.uposColor NlpVizTheme.light "NOUN") > 0.9` *)
  val uposColor : t -> string -> Color.t

  (* `nerColor theme label` resolves a highlight color for entity label `label` in `theme`.

     Strips leading BIO/BILOU/IOBES prefixes (`B-`, `I-`, `L-`, `U-`, `E-`, `S-`) before lookup.

     Example: `Color.approxEqual 1e~6 (NlpVizTheme.nerColor NlpVizTheme.light "B-PER", NlpVizTheme.nerColor NlpVizTheme.light "PER")` *)
  val nerColor : t -> string -> Color.t

  (* `subwordBandColor theme idx` returns the cyclic subword highlight color at 0-based index `idx`.

     Example: `Color.alpha (NlpVizTheme.subwordBandColor NlpVizTheme.colorblindSafe 0) > 0.5` *)
  val subwordBandColor : t -> int -> Color.t

  (* `sampleSpectrogram theme t` samples the perceptual spectrogram colormap of `theme` at `t` in `[0.0, 1.0]`.

     Example: `Color.alpha (NlpVizTheme.sampleSpectrogram NlpVizTheme.light 0.5) > 0.9` *)
  val sampleSpectrogram : t -> real -> Color.t

  (* `withSpectrogramCmap cmap theme` returns a copy of `theme` using colormap stops `cmap`.

     Example: `List.length (#spectrogramCmap (NlpVizTheme.withSpectrogramCmap ColorPalette.viridis NlpVizTheme.light)) = 11` *)
  val withSpectrogramCmap : (real * Color.t) list -> t -> t

  (* `withBase base theme` returns `theme` re-anchored onto `base`, adapting token, arc, and tier surfaces.

     Example: `#name (#base (NlpVizTheme.withBase (#base NlpVizTheme.dark) NlpVizTheme.light)) = "dark"` *)
  val withBase : VizTheme.t -> t -> t

  (* `contrastTextColor bg` returns high-contrast foreground text color (`Color.black` or `Color.white`) for `bg`.

     Example: `Color.contrastRatio (Color.black, NlpVizTheme.contrastTextColor Color.black) >= 7.0` *)
  val contrastTextColor : Color.t -> Color.t
end
