(* ANSI Common Lisp equality predicates (`EQ`, `EQL`, cycle-safe `EQUAL`,
   cycle-safe `EQUALP`) and deterministic `SXHASH` over `ClVal`
   (docs/plans/language/lisp.md, D20, M7).

   Area: Compiler and languages *)
signature CL_EQUAL =
sig
  (* `eq (a, b)` tests pointer/symbol/fixnum identity (`CL:EQ`). *)
  val eq : ClVal.cl_val * ClVal.cl_val -> bool

  (* `eql (a, b)` tests `CL:EQL` (same-type numeric/character value or `EQ`). *)
  val eql : ClVal.cl_val * ClVal.cl_val -> bool

  (* `equal (a, b)` tests cycle-safe structural equivalence (`CL:EQUAL`). *)
  val equal : ClVal.cl_val * ClVal.cl_val -> bool

  (* `equalp (a, b)` tests cycle-safe case/numeric-insensitive equivalence (`CL:EQUALP`). *)
  val equalp : ClVal.cl_val * ClVal.cl_val -> bool

  (* `sxhash v` returns a deterministic non-negative fixnum hash consistent with `equal`. *)
  val sxhash : ClVal.cl_val -> int

  (* `eqlHash v` returns a deterministic non-negative fixnum hash consistent with `eql`. *)
  val eqlHash : ClVal.cl_val -> int

  (* `equalpHash v` returns a deterministic non-negative fixnum hash consistent with `equalp`. *)
  val equalpHash : ClVal.cl_val -> int
end
