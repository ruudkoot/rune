(* Pretty-printing layout documents and summaries for `lib/math/pde`
   1D MOL, hyperbolic, 2D ALUGR MOL, 2D/3D elliptic, 2D FEM, and Black-Scholes
   PDE solutions using `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `DiffEqPretty`; `SparsePretty`; `TensorPretty`. *)
signature PDE_PRETTY =
sig
  (* Formatting options controlling numeric precision, item truncation, and line width. *)
  type print_options = {
    precision : int,
    maxItems : int,
    lineWidth : int
  }

  (* Default print options (`precision = 6`, `maxItems = 6`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `doc1dMol opts sol` builds a `unit Pretty.doc` summarizing 1D MOL solution `sol`. *)
  val doc1dMol : print_options -> Pde1dMol.solution -> unit Pretty.doc

  (* `docHyperbolic opts sol` builds a `unit Pretty.doc` summarizing hyperbolic solution `sol`. *)
  val docHyperbolic : print_options -> PdeHyperbolic.solution -> unit Pretty.doc

  (* `doc2dMol opts sol` builds a `unit Pretty.doc` summarizing 2D ALUGR MOL solution `sol`. *)
  val doc2dMol : print_options -> Pde2dMol.solution -> unit Pretty.doc

  (* `docElliptic2d opts res` builds a `unit Pretty.doc` summarizing 2D elliptic result `res`. *)
  val docElliptic2d : print_options -> PdeElliptic.result_2d -> unit Pretty.doc

  (* `docElliptic3d opts res` builds a `unit Pretty.doc` summarizing 3D elliptic result `res`. *)
  val docElliptic3d : print_options -> PdeElliptic.result_3d -> unit Pretty.doc

  (* `docFem2d opts sol` builds a `unit Pretty.doc` summarizing 2D FEM solution `sol`. *)
  val docFem2d : print_options -> PdeFem2d.solution -> unit Pretty.doc

  (* `docBlackScholes opts res` builds a `unit Pretty.doc` summarizing Black-Scholes PDE result `res`. *)
  val docBlackScholes : print_options -> PdeBlackScholes.pde_result -> unit Pretty.doc

  (* `toString1dMol sol` renders 1D MOL solution `sol` using `defaultOptions`. *)
  val toString1dMol : Pde1dMol.solution -> string

  (* `toStringHyperbolic sol` renders hyperbolic solution `sol` using `defaultOptions`. *)
  val toStringHyperbolic : PdeHyperbolic.solution -> string

  (* `toString2dMol sol` renders 2D ALUGR MOL solution `sol` using `defaultOptions`. *)
  val toString2dMol : Pde2dMol.solution -> string

  (* `toStringElliptic2d res` renders 2D elliptic result `res` using `defaultOptions`. *)
  val toStringElliptic2d : PdeElliptic.result_2d -> string

  (* `toStringElliptic3d res` renders 3D elliptic result `res` using `defaultOptions`. *)
  val toStringElliptic3d : PdeElliptic.result_3d -> string

  (* `toStringFem2d sol` renders 2D FEM solution `sol` using `defaultOptions`. *)
  val toStringFem2d : PdeFem2d.solution -> string

  (* `toStringBlackScholes res` renders Black-Scholes PDE result `res` using `defaultOptions`. *)
  val toStringBlackScholes : PdeBlackScholes.pde_result -> string
end
