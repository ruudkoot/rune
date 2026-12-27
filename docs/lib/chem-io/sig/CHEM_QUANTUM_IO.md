# signature CHEM_QUANTUM_IO

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_QUANTUM_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_quantum\_io\_sig.sml](../../../../lib/chem/io/chem_quantum_io_sig.sml) |

## Synopsis

```sml
signature CHEM_QUANTUM_IO
structure ChemQuantumIo :> CHEM_QUANTUM_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemQuantumIo`](../str/ChemQuantumIo.md) | Gaussian Cube volumetric I/O, Molden basis/MO/frequency codecs, and streaming ORCA/Gaussian/Psi4 log parsers. | [lib/chem/io/chem\_quantum\_io.sml](../../../../lib/chem/io/chem_quantum_io.sml) |

Quantum chemistry file I/O parsers and writers: Gaussian Cube volumetric
grids, Molden basis/MO/frequency files, and ORCA, Gaussian, and Psi4
quantum chemistry output logs.

## Contents

[Gaussian Cube File I/O](#gaussian-cube-file-io) &middot;
[Molden Format I/O](#molden-format-io) &middot;
[Quantum Chemistry Log Parsers (ORCA / Gaussian / Psi4)](#quantum-chemistry-log-parsers-orca--gaussian--psi4)

## Interface

<pre>
signature CHEM_QUANTUM_IO =
sig
  val <a href="#val-parsecube">parseCube</a> : string -&gt; ChemQuantum.cube_grid
  val <a href="#val-parsecubewith">parseCubeWith</a> : ChemLimits.limits -&gt; string -&gt; ChemQuantum.cube_grid
  val <a href="#val-tocube">toCube</a> : ChemQuantum.cube_grid -&gt; string
  val <a href="#val-parsemolden">parseMolden</a> : string -&gt; ChemQuantum.molden_doc
  val <a href="#val-parsemoldenwith">parseMoldenWith</a> : ChemLimits.limits -&gt; string -&gt; ChemQuantum.molden_doc
  val <a href="#val-tomolden">toMolden</a> : ChemQuantum.molden_doc -&gt; string
  type <a href="#type-qc_result">qc_result</a> = {
    <a href="#fld-qc_result.program">program</a> : string,
    <a href="#fld-qc_result.coords">coords</a> : Geom3d.point3 vector,
    <a href="#fld-qc_result.atomicnums">atomicNums</a> : int vector,
    <a href="#fld-qc_result.scfenergies">scfEnergies</a> : real list,
    <a href="#fld-qc_result.moenergies">moEnergies</a> : real vector,
    <a href="#fld-qc_result.homoindex">homoIndex</a> : int option,
    <a href="#fld-qc_result.mulcharges">mulCharges</a> : real vector option,
    <a href="#fld-qc_result.lowdincharges">lowdinCharges</a> : real vector option,
    <a href="#fld-qc_result.dipole">dipole</a> : Geom3d.vec3 option,
    <a href="#fld-qc_result.vibfreqs">vibFreqs</a> : real vector,
    <a href="#fld-qc_result.basiscount">basisCount</a> : int,
    <a href="#fld-qc_result.converged">converged</a> : bool
  }
  val <a href="#val-parseorcalog">parseOrcaLog</a> : string -&gt; qc_result
  val <a href="#val-parseorcalogwith">parseOrcaLogWith</a> : ChemLimits.limits -&gt; string -&gt; qc_result
  val <a href="#val-parsegaussianlog">parseGaussianLog</a> : string -&gt; qc_result
  val <a href="#val-parsegaussianlogwith">parseGaussianLogWith</a> : ChemLimits.limits -&gt; string -&gt; qc_result
  val <a href="#val-parsepsi4log">parsePsi4Log</a> : string -&gt; qc_result
  val <a href="#val-parsepsi4logwith">parsePsi4LogWith</a> : ChemLimits.limits -&gt; string -&gt; qc_result
  val <a href="#val-parseqclog">parseQcLog</a> : string -&gt; qc_result
end
</pre>

## Gaussian Cube File I/O

### <a name="val-parsecube"></a>`parseCube`

```sml
val parseCube : string -> ChemQuantum.cube_grid
```

`parseCube s` parses a Gaussian Cube file string `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed Cube syntax or exceeded [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n2 1.0 0.0 0.0\n2 0.0 1.0 0.0\n2 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7\n" in #counts g = (2, 2, 2) andalso Vector.length (#values g) = 8 end`

### <a name="val-parsecubewith"></a>`parseCubeWith`

```sml
val parseCubeWith : ChemLimits.limits -> string -> ChemQuantum.cube_grid
```

`parseCubeWith lim s` parses a Gaussian Cube file string `s` enforcing resource limits `lim`.

Checks `nx > 0`, `ny > 0`, `nz > 0`, `nx * ny * nz <= #maxCubeGridPoints lim` in [`IntInf`](../../basis/str/IntInf.md),
and `natoms <= #maxAtoms lim` before allocating the grid vector.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim`.

**Example** `let val g = parseCubeWith ChemLimits.strict "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n6 6.0 0.0 0.0 0.0\n1.5\n" in Vector.sub (#atomicNums g, 0) = 6 end`

### <a name="val-tocube"></a>`toCube`

```sml
val toCube : ChemQuantum.cube_grid -> string
```

`toCube grid` serializes `grid` into standard Gaussian Cube text format.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if array lengths or grid counts are inconsistent.

**Example** `let val g = parseCube "t\nc\n1 0.0 0.0 0.0\n1 1.0 0.0 0.0\n1 0.0 1.0 0.0\n1 0.0 0.0 1.0\n1 1.0 0.0 0.0 0.0\n0.25\n" val g2 = parseCube (toCube g) in Real.abs (Vector.sub (#values g2, 0) - 0.25) < 1.0e~4 end`

## Molden Format I/O

### <a name="val-parsemolden"></a>`parseMolden`

```sml
val parseMolden : string -> ChemQuantum.molden_doc
```

`parseMolden s` parses a Molden format string `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n[GTO]\n1 0\ns 1 1.0\n1.0 1.0\n\n[MO]\nSym= 1a\nEne= -0.5\nSpin= Alpha\nOccup= 2.0\n1 1.0\n" in Vector.length (#atoms m) = 1 end`

### <a name="val-parsemoldenwith"></a>`parseMoldenWith`

```sml
val parseMoldenWith : ChemLimits.limits -> string -> ChemQuantum.molden_doc
```

`parseMoldenWith lim s` parses a Molden format string `s` enforcing resource limits `lim`.

Converts `[Atoms] Angs` coordinates to Bohr using CODATA 2022 [`ChemQuantum.angToBohr`](../../chem/sig/CHEM_QUANTUM.md#val-angtobohr) and preserves `[Atoms] AU` coordinates directly.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim`.

**Example** `let val m = parseMoldenWith ChemLimits.strict "[Molden Format]\n[Atoms] AU\nHe 1 2 0.0 0.0 0.0\n" in #atomicNum (Vector.sub (#atoms m, 0)) = 2 end`

### <a name="val-tomolden"></a>`toMolden`

```sml
val toMolden : ChemQuantum.molden_doc -> string
```

`toMolden doc` serializes `doc` into Molden format text with `[Atoms] AU`.

**Example** `let val m = parseMolden "[Molden Format]\n[Atoms] AU\nH 1 1 0.0 0.0 0.0\n" val m2 = parseMolden (toMolden m) in Vector.length (#atoms m2) = 1 end`

## Quantum Chemistry Log Parsers (ORCA / Gaussian / Psi4)

### <a name="type-qc_result"></a>`qc_result`

```sml
type qc_result = {
  program : string,
  coords : Geom3d.point3 vector,
  atomicNums : int vector,
  scfEnergies : real list,
  moEnergies : real vector,
  homoIndex : int option,
  mulCharges : real vector option,
  lowdinCharges : real vector option,
  dipole : Geom3d.vec3 option,
  vibFreqs : real vector,
  basisCount : int,
  converged : bool
}
```

Normalized cclib-style electronic structure summary (`coords` in Angstrom, energies in Hartree, `dipole` in Debye, `vibFreqs` in cm^-1).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qc_result.program"></a>`program` | `string` |  |
| <a name="fld-qc_result.coords"></a>`coords` | `Geom3d.point3 vector` |  |
| <a name="fld-qc_result.atomicnums"></a>`atomicNums` | `int vector` |  |
| <a name="fld-qc_result.scfenergies"></a>`scfEnergies` | `real list` |  |
| <a name="fld-qc_result.moenergies"></a>`moEnergies` | `real vector` |  |
| <a name="fld-qc_result.homoindex"></a>`homoIndex` | `int option` |  |
| <a name="fld-qc_result.mulcharges"></a>`mulCharges` | `real vector option` |  |
| <a name="fld-qc_result.lowdincharges"></a>`lowdinCharges` | `real vector option` |  |
| <a name="fld-qc_result.dipole"></a>`dipole` | `Geom3d.vec3 option` |  |
| <a name="fld-qc_result.vibfreqs"></a>`vibFreqs` | `real vector` |  |
| <a name="fld-qc_result.basiscount"></a>`basisCount` | `int` |  |
| <a name="fld-qc_result.converged"></a>`converged` | `bool` |  |

### <a name="val-parseorcalog"></a>`parseOrcaLog`

```sml
val parseOrcaLog : string -> qc_result
```

`parseOrcaLog s` parses an ORCA output log string `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed numbers or exceeded [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val r = parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -76.342848\nORCA TERMINATED NORMALLY\n" in #program r = "ORCA" andalso #converged r end`

### <a name="val-parseorcalogwith"></a>`parseOrcaLogWith`

```sml
val parseOrcaLogWith : ChemLimits.limits -> string -> qc_result
```

`parseOrcaLogWith lim s` parses an ORCA output log string `s` in bounded memory under `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

**Example** `let val r = parseOrcaLogWith ChemLimits.strict "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.11\n" in List.length (#scfEnergies r) = 1 end`

### <a name="val-parsegaussianlog"></a>`parseGaussianLog`

```sml
val parseGaussianLog : string -> qc_result
```

`parseGaussianLog s` parses a Gaussian output log string `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed numbers or exceeded [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val r = parseGaussianLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026772\nNormal termination of Gaussian\n" in #program r = "Gaussian" andalso #converged r end`

### <a name="val-parsegaussianlogwith"></a>`parseGaussianLogWith`

```sml
val parseGaussianLogWith : ChemLimits.limits -> string -> qc_result
```

`parseGaussianLogWith lim s` parses a Gaussian output log string `s` in bounded memory under `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

**Example** `let val r = parseGaussianLogWith ChemLimits.strict "SCF Done:  E(RHF) =  -1.11\n" in List.length (#scfEnergies r) = 1 end`

### <a name="val-parsepsi4log"></a>`parsePsi4Log`

```sml
val parsePsi4Log : string -> qc_result
```

`parsePsi4Log s` parses a Psi4 output log string `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed numbers or exceeded [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Example** `let val r = parsePsi4Log "Psi4: An Open-Source Ab Initio Electronic Structure Package\n@DF-RHF Final Energy:   -76.026772\nPsi4 exiting successfully\n" in #program r = "Psi4" andalso #converged r end`

### <a name="val-parsepsi4logwith"></a>`parsePsi4LogWith`

```sml
val parsePsi4LogWith : ChemLimits.limits -> string -> qc_result
```

`parsePsi4LogWith lim s` parses a Psi4 output log string `s` in bounded memory under `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on exceeded `maxInputBytes`/`maxAtoms` or malformed numbers.

**Example** `let val r = parsePsi4LogWith ChemLimits.strict "@RHF Final Energy:   -1.11\n" in List.length (#scfEnergies r) = 1 end`

### <a name="val-parseqclog"></a>`parseQcLog`

```sml
val parseQcLog : string -> qc_result
```

`parseQcLog s` auto-detects ORCA, Gaussian, or Psi4 format and parses `s`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if the log format is unrecognized.

**Example** `let val r = parseQcLog "Entering Gaussian System\nSCF Done:  E(RHF) =  -76.026\n" in #program r = "Gaussian" end`

## See also

`CHEM_QUANTUM`, `CHEM_ERROR`, `CHEM_LIMITS`, `CHEM_ELEMENT`, `ByteSource`

---

<sub>Generated by runedoc from lib/chem/io/chem\_quantum\_io\_sig.sml; do not edit.</sub>
