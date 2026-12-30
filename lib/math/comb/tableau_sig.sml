(* Standard, semistandard, and skew Young tableaux in English notation,
   hook-length dimensions, Robinson-Schensted-Knuth bijection, Jeu de Taquin,
   Schutzenberger evacuation, and the plactic monoid.

   Area: Mathematics

   Equivalents: Magma V2.30 `Tableau`, `StandardTableaux`, `TableauxOfShape`,
   `IsStandard`, `IsSkew`, `Shape`, `InnerShape`, `Weight`, `RowWord`,
   `ColumnWord`, `HookLength`, `NumberOfStandardTableaux`, `RowInsert`,
   `RSKCorrespondence`, `InverseRSKCorrespondence`, `JeuDeTaquin`, `Rectify`,
   `Evacuation`, `IsKnuthEquivalent`, `PlacticMonoid`. *)
signature TABLEAU =
sig
  (* ---- Types ---- *)

  (* Integer partition represented as a weakly decreasing list of positive parts (`[]` for zero). *)
  type partition = int list

  (* Finite word over positive integer letters `1, 2, ...`. *)
  type word = int list

  (* Immutable straight or skew Young tableau with positive integer entries, admitting structural equality. *)
  eqtype t

  (* ---- Construction and inspection ---- *)

  (* The empty straight Young tableau of shape `[]`. *)
  val empty : t

  (* `fromRows rows` builds a straight Young tableau from weakly decreasing non-empty rows of positive integers.

     Does not require entries to be semistandard; use `isSemistandard` or `isStandard` to test validity.

     Raises: `MathError.Error` with `Domain` if any row is empty, row lengths are not weakly decreasing, or any entry is `<= 0`.

     Equivalents: Magma V2.30 `Tableau`. *)
  val fromRows : int list list -> t

  (* `fromSkew {inner, rows}` builds a skew Young tableau of shape `lambda / inner` from inner offset partition and row entries.

     Row `i` has offset `inner_i` (or `0` beyond `inner`) and outer length `inner_i + length (row_i)`.

     Raises: `MathError.Error` with `Domain` if `inner` or outer shape is invalid, `length rows < length inner`, or any entry is `<= 0`.

     Equivalents: Magma V2.30 `Tableau`. *)
  val fromSkew : {inner : partition, rows : int list list} -> t

  (* `rows t` returns the entries of each row of `t` from top to bottom, left to right.

     Equivalents: Magma V2.30 `Rows`. *)
  val rows : t -> int list list

  (* `shape t` returns the outer partition `lambda` of `t`.

     Equivalents: Magma V2.30 `Shape`, `OuterShape`. *)
  val shape : t -> partition

  (* `innerShape t` returns the inner partition `mu` of `t` (`[]` for straight tableaux).

     Equivalents: Magma V2.30 `InnerShape`. *)
  val innerShape : t -> partition

  (* `isSkew t` returns `true` iff `innerShape t` is non-empty.

     Equivalents: Magma V2.30 `IsSkew`. *)
  val isSkew : t -> bool

  (* `isStraight t` returns `true` iff `innerShape t` is empty. *)
  val isStraight : t -> bool

  (* `size t` returns the number of boxes `|shape t| - |innerShape t|` in `t`.

     Equivalents: Magma V2.30 `Weight` (total size). *)
  val size : t -> int

  (* `entry (t, r, c)` returns `SOME v` at 0-based cell `(r, c)` inside `t`, or `NONE` if outside the skew diagram. *)
  val entry : t * int * int -> int option

  (* `isSemistandard t` returns `true` iff rows are weakly increasing left-to-right and columns strictly increasing top-to-bottom.

     Equivalents: Magma V2.30 `IsSemistandard`. *)
  val isSemistandard : t -> bool

  (* `isStandard t` returns `true` iff `t` is semistandard and its entries are each of `1 .. size t` exactly once.

     Equivalents: Magma V2.30 `IsStandard`. *)
  val isStandard : t -> bool

  (* `content t` returns the content vector `[c_1, ..., c_m]` where `c_k` is the multiplicity of `k` in `t`.

     Equivalents: Magma V2.30 `Content`, `Weight`. *)
  val content : t -> int list

  (* `weight t` is an alias for `content t`, returning entry multiplicities `[c_1, ..., c_m]`.

     Equivalents: Magma V2.30 `Weight`. *)
  val weight : t -> int list

  (* `readingWord t` returns the row reading word of `t`, read bottom row to top row and left to right within each row.

     For any straight semistandard `t`, `#1 (rsk (readingWord t)) = t`.

     Equivalents: Magma V2.30 `RowWord`, `Word`. *)
  val readingWord : t -> word

  (* `columnWord t` returns the column reading word of `t`, read left to right and bottom to top within each column.

     Equivalents: Magma V2.30 `ColumnWord`. *)
  val columnWord : t -> word

  (* `conjugate t` returns the transposed tableau of shape `lambda' / mu'` obtained by reflecting across the main diagonal.

     Equivalents: Magma V2.30 `Conjugate`. *)
  val conjugate : t -> t

  (* `toString t` formats `t` as a multi-line ASCII diagram with `.` for inner skew cells. *)
  val toString : t -> string

  (* ---- Hook lengths, dimensions, and enumeration ---- *)

  (* `hookLength (lambda, r, c)` computes the hook length `h_lambda(r, c)` at 0-based cell `(r, c)` in `lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` is invalid or `(r, c)` lies outside `lambda`.

     Equivalents: Magma V2.30 `HookLength`. *)
  val hookLength : partition * int * int -> int

  (* `hookLengths lambda` returns the diagram of hook lengths of partition `lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` is not a valid partition. *)
  val hookLengths : partition -> int list list

  (* `dimension lambda` computes the number `f^lambda` of standard Young tableaux of shape `lambda` via the hook-length formula.

     Raises: `MathError.Error` with `Domain` if `lambda` is not a valid partition.

     Equivalents: Magma V2.30 `NumberOfStandardTableaux`; SymPy `Dimension`. *)
  val dimension : partition -> IntInf.int

  (* `semistandardCount (lambda, k)` computes the exact number of semistandard tableaux of shape `lambda` with entries in `1..k`.

     Uses the Stanley hook-content formula. Returns `0` when `k < length lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` is invalid or `k < 0`.

     Equivalents: Magma V2.30 `NumberOfTableauxOnAlphabet`. *)
  val semistandardCount : partition * int -> IntInf.int

  (* `standardTableaux lambda` enumerates all standard Young tableaux of shape `lambda`.

     Raises: `MathError.Error` with `Domain` if `lambda` is invalid, or `Budget` if `dimension lambda` exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `StandardTableaux`. *)
  val standardTableaux : partition -> t list

  (* `semistandardTableaux (lambda, k)` enumerates all semistandard Young tableaux of shape `lambda` with entries in `1..k`.

     Raises: `MathError.Error` with `Domain` if `lambda` is invalid or `k < 0`, or `Budget` if count exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `TableauxOfShape`, `TableauxOnAlphabet`. *)
  val semistandardTableaux : partition * int -> t list

  (* ---- Robinson-Schensted-Knuth correspondence ---- *)

  (* `rowInsert (t, x)` performs Schensted row insertion of positive integer `x` into straight semistandard `t`.

     Returns `(t', (r, c))` where `(r, c)` is the 0-based position of the newly created outer corner box.

     Raises: `MathError.Error` with `Domain` if `t` is skew or not semistandard, or `x <= 0`.

     Equivalents: Magma V2.30 `RowInsert`. *)
  val rowInsert : t * int -> t * (int * int)

  (* `rowExtract (t, (r, c))` performs reverse Schensted row bumping from outer corner `(r, c)` of straight semistandard `t`.

     Returns `(t', x)` inverting `rowInsert`.

     Raises: `MathError.Error` with `Domain` if `t` is skew or not semistandard, or `(r, c)` is not a removable outer corner. *)
  val rowExtract : t * (int * int) -> t * int

  (* `rsk w` computes the Robinson-Schensted-Knuth pair `(P, Q)` for word `w` over positive integers.

     `P` is a straight semistandard insertion tableau and `Q` is a straight standard recording tableau of the same shape.

     Raises: `MathError.Error` with `Domain` if any letter in `w` is `<= 0`.

     Equivalents: Magma V2.30 `RSKCorrespondence`. *)
  val rsk : word -> t * t

  (* `rskInverse (p, q)` recovers the unique word `w` whose RSK pair is `(p, q)`.

     Raises: `MathError.Error` with `Domain` if `p` is not straight semistandard, `q` is not straight standard, or shapes differ.

     Equivalents: Magma V2.30 `InverseRSKCorrespondence`. *)
  val rskInverse : t * t -> word

  (* `rskBiword pairs` computes the generalized RSK pair `(P, Q)` of same-shape straight semistandard tableaux for biword `pairs`.

     Pairs `(u, v)` are sorted lexicographically by `u` then `v` before inserting `v` into `P` and recording `u` in `Q`.

     Raises: `MathError.Error` with `Domain` if any entry is `<= 0`.

     Equivalents: Magma V2.30 `RSKCorrespondence`. *)
  val rskBiword : (int * int) list -> t * t

  (* `rskBiwordInverse (p, q)` recovers the sorted biword whose generalized RSK pair is `(p, q)`.

     Raises: `MathError.Error` with `Domain` if `p` or `q` is not straight semistandard or their shapes differ.

     Equivalents: Magma V2.30 `InverseRSKCorrespondence`. *)
  val rskBiwordInverse : t * t -> (int * int) list

  (* ---- Jeu de Taquin, Schutzenberger evacuation, and plactic monoid ---- *)

  (* `jeuDeTaquin (t, (r, c))` performs one inward Jeu de Taquin slide of skew semistandard `t` into 0-based inner corner `(r, c)`.

     Raises: `MathError.Error` with `Domain` if `t` is not semistandard or `(r, c)` is not an inner corner of `innerShape t`.

     Equivalents: Magma V2.30 `JeuDeTaquin`. *)
  val jeuDeTaquin : t * (int * int) -> t

  (* `rectify t` repeatedly applies inward Jeu de Taquin slides to convert skew semistandard `t` into its unique straight rectification.

     Raises: `MathError.Error` with `Domain` if `t` is not semistandard.

     Equivalents: Magma V2.30 `Rectify`. *)
  val rectify : t -> t

  (* `promotion t` applies one Bender-Knuth promotion step `t_{hi-1} ... t_lo` to semistandard tableau `t`.

     Operates on the intrinsic alphabet `[lo..hi]` spanned by the entries of `t` (`1..n` for any SYT).

     Raises: `MathError.Error` with `Domain` if `t` is not semistandard.

     Equivalents: Magma V2.30 `Promotion`. *)
  val promotion : t -> t

  (* `evacuation t` computes the Schutzenberger evacuation involution of semistandard tableau `t`.

     Preserves shape, reverses content over `[min..max]`, and satisfies `evacuation (evacuation t) = t`.

     Raises: `MathError.Error` with `Domain` if `t` is not semistandard.

     Equivalents: Magma V2.30 `Evacuation`. *)
  val evacuation : t -> t

  (* `dualEvacuation t` computes the Schutzenberger dual evacuation (coevacuation) involution of semistandard tableau `t`.

     Preserves shape, satisfies `dualEvacuation (dualEvacuation t) = t`, and on straight SYTs obeys `dualEvacuation (evacuation t) = promotion^n t`.

     Raises: `MathError.Error` with `Domain` if `t` is not semistandard.

     Equivalents: Magma V2.30 `DualEvacuation`. *)
  val dualEvacuation : t -> t

  (* `knuthEquivalent (u, v)` tests whether words `u` and `v` are Knuth (plactic) equivalent (`#1 (rsk u) = #1 (rsk v)`).

     Raises: `MathError.Error` with `Domain` if any letter in `u` or `v` is `<= 0`.

     Equivalents: Magma V2.30 `IsKnuthEquivalent`. *)
  val knuthEquivalent : word * word -> bool

  (* `placticProduct (t1, t2)` multiplies straight semistandard tableaux `t1` and `t2` in the plactic monoid.

     Equals `#1 (rsk (readingWord t1 @ readingWord t2))`, forming an associative monoid with identity `empty`.

     Raises: `MathError.Error` with `Domain` if either tableau is skew or not semistandard.

     Equivalents: Magma V2.30 `PlacticMonoid` product. *)
  val placticProduct : t * t -> t
end
