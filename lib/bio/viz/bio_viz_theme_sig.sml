(* Colorblind-safe bioinformatics color palettes and publication visual themes
   for nucleotides, amino acids (ClustalX / RasMol / hydrophobicity), Phred
   quality ramps, gene features, variant classes, and phylogenetic clades over
   `lib/color` and `lib/viz`.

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
  type theme = {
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
  val publication : theme

  (* High-contrast dark-background theme for screens and slide decks. *)
  val dark : theme

  (* Grayscale print-safe theme using luminance and stroke-pattern distinctions. *)
  val grayscale : theme
end
