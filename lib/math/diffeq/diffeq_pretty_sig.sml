(* Pretty-printing layout documents and summaries for `lib/math/diffeq`
   IVP, DAE, BVP, Sturm-Liouville, and integral-equation solutions using
   `lib/pretty`.

   Area: Numerical computing and statistics

   Equivalents: `TensorPretty`; `SparsePretty`. *)
signature DIFFEQ_PRETTY =
sig
  (* Formatting options controlling numeric precision, item truncation, and line width. *)
  type print_options = {
    precision : int,
    maxItems : int,
    lineWidth : int
  }

  (* Default print options (`precision = 6`, `maxItems = 6`, `lineWidth = 80`). *)
  val defaultOptions : print_options

  (* `docIvp opts sol` builds a `unit Pretty.doc` summarizing IVP solution `sol`. *)
  val docIvp : print_options -> Ivp.solution -> unit Pretty.doc

  (* `docDae opts sol` builds a `unit Pretty.doc` summarizing DAE solution `sol`. *)
  val docDae : print_options -> Dae.solution -> unit Pretty.doc

  (* `docBvp opts sol` builds a `unit Pretty.doc` summarizing BVP solution `sol`. *)
  val docBvp : print_options -> Bvp.solution -> unit Pretty.doc

  (* `docSlEigenvalue opts r` builds a `unit Pretty.doc` summarizing Sturm-Liouville eigenvalue `r`. *)
  val docSlEigenvalue : print_options -> SturmLiouville.eigenvalue_result -> unit Pretty.doc

  (* `docSlEigenpair opts r` builds a `unit Pretty.doc` summarizing Sturm-Liouville eigenpair `r`. *)
  val docSlEigenpair : print_options -> SturmLiouville.eigenpair_result -> unit Pretty.doc

  (* `docIntEq opts sol` builds a `unit Pretty.doc` summarizing integral-equation solution `sol`. *)
  val docIntEq : print_options -> IntEq.solution -> unit Pretty.doc

  (* `toStringIvp sol` renders IVP solution `sol` using `defaultOptions`. *)
  val toStringIvp : Ivp.solution -> string

  (* `toStringDae sol` renders DAE solution `sol` using `defaultOptions`. *)
  val toStringDae : Dae.solution -> string

  (* `toStringBvp sol` renders BVP solution `sol` using `defaultOptions`. *)
  val toStringBvp : Bvp.solution -> string

  (* `toStringSlEigenvalue r` renders Sturm-Liouville eigenvalue `r` using `defaultOptions`. *)
  val toStringSlEigenvalue : SturmLiouville.eigenvalue_result -> string

  (* `toStringSlEigenpair r` renders Sturm-Liouville eigenpair `r` using `defaultOptions`. *)
  val toStringSlEigenpair : SturmLiouville.eigenpair_result -> string

  (* `toStringIntEq sol` renders integral-equation solution `sol` using `defaultOptions`. *)
  val toStringIntEq : IntEq.solution -> string
end
