(* Colorblind-safe bioinformatics palettes and visual themes for nucleotides,
   amino acids, Phred qualities, gene features, and phylogenetic clades.

   Area: Science and engineering *)
signature BIO_VIZ_THEME =
sig
  (* ---- Types ---- *)

  (* Standard amino-acid coloring schemes. *)
  datatype protein_palette =
      ClustalX
    | RasMol
    | Hydrophobicity
    | Zappo

  (* Complete bioinformatics visualization theme extending `VizTheme.t`. *)
  type t = {
    base : VizTheme.t,
    nucleotideColor : char -> Color.t,
    proteinColor : protein_palette -> char -> Color.t,
    qualColor : int -> Color.t,
    exonFill : Color.t,
    cdsFill : Color.t,
    utrFill : Color.t,
    intronStroke : Color.t,
    plusStrandFill : Color.t,
    minusStrandFill : Color.t,
    mismatchFill : Color.t,
    indelStroke : Color.t,
    branchStroke : Color.t,
    cladePalette : Color.t vector
  }

  (* ---- Presets ---- *)

  (* Clean light publication theme with Okabe-Ito colorblind-safe nucleotide and clade colors. *)
  val publication : t

  (* High-contrast dark-background theme for screens and slide decks. *)
  val dark : t

  (* Grayscale print-safe theme using luminance and stroke-pattern distinctions. *)
  val grayscale : t

  (* `withBase base theme` returns `theme` re-anchored onto `base`, adapting branch and intron contrast.

     Example: `#name (#base (withBase (#base dark) publication)) = "dark"` *)
  val withBase : VizTheme.t -> t -> t
end
