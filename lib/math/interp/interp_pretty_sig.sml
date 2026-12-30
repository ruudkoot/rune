(* Pretty-printing layout documents and summaries for `lib/math/interp`
   interpolants, B-spline curves and surfaces, Chebyshev polynomials, Remez
   certificates, and rational approximants using `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `TensorPretty`; `SparsePretty`. *)
signature INTERP_PRETTY =
sig
  (* Formatting options controlling numeric precision, item truncation, and line width. *)
  type print_options = {
    precision : int,
    maxItems : int,
    lineWidth : int
  }

  (* Default print options (`precision = 6`, `maxItems = 8`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `doc1d opts p` builds a `unit Pretty.doc` summarizing 1D interpolant `p`. *)
  val doc1d : print_options -> Interp1d.t -> unit Pretty.doc

  (* `docGrid opts g` builds a `unit Pretty.doc` summarizing regular-grid interpolant `g`. *)
  val docGrid : print_options -> InterpGrid.t -> unit Pretty.doc

  (* `docScattered opts s` builds a `unit Pretty.doc` summarizing scattered interpolant `s`. *)
  val docScattered : print_options -> InterpScattered.t -> unit Pretty.doc

  (* `docCurve opts c` builds a `unit Pretty.doc` summarizing 1D B-spline curve `c`. *)
  val docCurve : print_options -> BSplineFit.curve -> unit Pretty.doc

  (* `docSurface opts s` builds a `unit Pretty.doc` summarizing 2D B-spline surface `s`. *)
  val docSurface : print_options -> BSplineFit.surface -> unit Pretty.doc

  (* `docCheb1d opts p` builds a `unit Pretty.doc` summarizing 1D Chebyshev series `p`. *)
  val docCheb1d : print_options -> ChebFit.poly1d -> unit Pretty.doc

  (* `docCheb2d opts p` builds a `unit Pretty.doc` summarizing 2D Chebyshev series `p`. *)
  val docCheb2d : print_options -> ChebFit.poly2d -> unit Pretty.doc

  (* `docRemez opts r` builds a `unit Pretty.doc` summarizing Remez minimax certificate `r`. *)
  val docRemez : print_options -> MinimaxFit.remez_result -> unit Pretty.doc

  (* `docRational opts r` builds a `unit Pretty.doc` summarizing real rational approximant `r`. *)
  val docRational : print_options -> RationalApprox.t -> unit Pretty.doc

  (* `docRationalComplex opts r` builds a `unit Pretty.doc` summarizing complex rational approximant `r`. *)
  val docRationalComplex : print_options -> RationalApprox.complex_t -> unit Pretty.doc

  (* `toString1d p` renders `p` using `defaultOptions`. *)
  val toString1d : Interp1d.t -> string

  (* `toStringGrid g` renders `g` using `defaultOptions`. *)
  val toStringGrid : InterpGrid.t -> string

  (* `toStringScattered s` renders `s` using `defaultOptions`. *)
  val toStringScattered : InterpScattered.t -> string

  (* `toStringCurve c` renders `c` using `defaultOptions`. *)
  val toStringCurve : BSplineFit.curve -> string

  (* `toStringSurface s` renders `s` using `defaultOptions`. *)
  val toStringSurface : BSplineFit.surface -> string

  (* `toStringCheb1d p` renders `p` using `defaultOptions`. *)
  val toStringCheb1d : ChebFit.poly1d -> string

  (* `toStringCheb2d p` renders `p` using `defaultOptions`. *)
  val toStringCheb2d : ChebFit.poly2d -> string

  (* `toStringRemez r` renders `r` using `defaultOptions`. *)
  val toStringRemez : MinimaxFit.remez_result -> string

  (* `toStringRational r` renders `r` using `defaultOptions`. *)
  val toStringRational : RationalApprox.t -> string

  (* `toStringRationalComplex r` renders `r` using `defaultOptions`. *)
  val toStringRationalComplex : RationalApprox.complex_t -> string
end
