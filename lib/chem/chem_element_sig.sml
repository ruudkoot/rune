(* IUPAC periodic table (Z = 0..118), CIAAW/AME2020 isotope masses and
   natural abundances, radii, electronegativities, CPK colors, Hill formulas,
   and exact polynomial-convolution isotopic envelopes.

   Area: Science and engineering

   See also: `CHEM_ERROR`, `CHEM_MOL` *)
signature CHEM_ELEMENT =
sig
  (* A single nuclide entry with integer mass number, exact atomic mass (Da), and natural fractional abundance in `[0.0, 1.0]`. *)
  type isotope = {
    massNumber : int,
    mass : real,
    abundance : real
  }

  (* Full chemical element record for atomic numbers `0 .. 118` (`0` is dummy `"*"`). *)
  type element = {
    atomicNum : int,
    symbol : string,
    name : string,
    atomicWeight : real,
    exactMass : real,
    covalentRadius : real,
    vdwRadius : real,
    electronegativity : real option,
    defaultValences : int list,
    cpkRgb : Word8.word * Word8.word * Word8.word,
    group : int option,
    period : int,
    isotopes : isotope list
  }

  (* Molecular composition as `(atomicNum, count)` pairs. *)
  type formula_counts = (int * int) list

  (* Highest supported atomic number (`118`, Oganesson).

     Example: `maxAtomicNum = 118` *)
  val maxAtomicNum : int

  (* `byAtomicNum z` returns `SOME elem` for `0 <= z <= 118`, or `NONE` if out of range.

     Example: `Option.map #symbol (byAtomicNum 6) = SOME "C"` *)
  val byAtomicNum : int -> element option

  (* `bySymbol sym` looks up an element by its symbol (case-insensitive, `"*"` for `0`).

     Example: `Option.map #atomicNum (bySymbol "Fe") = SOME 26` *)
  val bySymbol : string -> element option

  (* `byName name` looks up an element by its IUPAC English name (case-insensitive).

     Example: `Option.map #atomicNum (byName "Oxygen") = SOME 8` *)
  val byName : string -> element option

  (* `get z` returns the element record for `z`.

     Raises: `ChemError.Error` with `Valence` if `z < 0` or `z > 118`.

     Example: `#symbol (get 79) = "Au"` *)
  val get : int -> element

  (* `symbol z` returns the IUPAC symbol for atomic number `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `symbol 1 = "H" andalso symbol 0 = "*"` *)
  val symbol : int -> string

  (* `atomicWeight z` returns the standard IUPAC atomic weight (g/mol) for `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `Real.abs (atomicWeight 6 - 12.011) < 0.01` *)
  val atomicWeight : int -> real

  (* `monoisotopicMass z` returns the exact mass (Da) of the most abundant natural isotope of `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `Real.== (monoisotopicMass 6, 12.0)` *)
  val monoisotopicMass : int -> real

  (* `isotopeMass (z, massNum)` returns the exact mass (Da) of nuclide `(z, massNum)`, or `NONE`.

     Example: `case isotopeMass (6, 13) of SOME m => Real.abs (m - 13.00335484) < 1.0e~6 | NONE => false` *)
  val isotopeMass : int * int -> real option

  (* `covalentRadius z` returns the covalent radius in Angstroms for `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `#covalentRadius (get 6) > 0.5` *)
  val covalentRadius : int -> real

  (* `vdwRadius z` returns the van der Waals radius in Angstroms for `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `vdwRadius 6 > covalentRadius 6` *)
  val vdwRadius : int -> real

  (* `electronegativity z` returns the Pauling electronegativity of `z`, or `NONE` if undefined.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `case electronegativity 9 of SOME e => Real.abs (e - 3.98) < 0.05 | NONE => false` *)
  val electronegativity : int -> real option

  (* `defaultValences z` returns the standard neutral bonding valences for `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `defaultValences 6 = [4]` *)
  val defaultValences : int -> int list

  (* `cpkColor z` returns the Jmol/CPK `(R, G, B)` byte triple for `z`.

     Raises: `ChemError.Error` with `Valence` if `z` is out of range.

     Example: `cpkColor 1 = (0w255, 0w255, 0w255)` *)
  val cpkColor : int -> Word8.word * Word8.word * Word8.word

  (* `allElements ()` returns all element records in ascending atomic number order `0 .. 118`.

     Example: `length (allElements ()) = 119` *)
  val allElements : unit -> element list

  (* `hillFormula counts` formats `counts` in canonical Hill system notation (`C` then `H`, then alphabetical).

     Raises: `ChemError.Error` with `Valence` on invalid atomic numbers or negative counts.

     Example: `hillFormula [(1, 2), (8, 1)] = "H2O" andalso hillFormula [(1, 6), (6, 2), (8, 1)] = "C2H6O"` *)
  val hillFormula : formula_counts -> string

  (* `exactMass counts` returns the monoisotopic neutral exact mass (Da) for `counts`.

     Raises: `ChemError.Error` with `Valence` on invalid atomic numbers or negative counts.

     Example: `Real.abs (exactMass [(6, 1), (1, 4)] - 16.031300128) < 1.0e~6` *)
  val exactMass : formula_counts -> real

  (* `averageMass counts` returns the standard IUPAC average molecular weight (g/mol) for `counts`.

     Raises: `ChemError.Error` with `Valence` on invalid atomic numbers or negative counts.

     Example: `Real.abs (averageMass [(1, 2), (8, 1)] - 18.015) < 0.01` *)
  val averageMass : formula_counts -> real

  (* `isotopicEnvelope {threshold, resolution} counts` computes the exact isotopic peak envelope `(mass, probability)` by polynomial convolution.

     Peaks closer in mass than `resolution` are merged by probability-weighted averaging, and peaks below `threshold` are pruned.

     Raises: `ChemError.Error` on invalid elements, negative counts, or negative/non-finite parameters.

     Example: `let val env = isotopicEnvelope {threshold = 0.01, resolution = 0.01} [(17, 1)] in length env = 2 end` *)
  val isotopicEnvelope : {threshold : real, resolution : real} -> formula_counts -> (real * real) list
end
