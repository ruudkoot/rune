# Magma V2.30-1: `RadicalLayers` and `SocleLayers` crash with `Image(Map, Mod*Elt)` type error in `modblock.m`

## Status: not reported

Nothing in this directory has been sent upstream. Confirmed live on Magma
V2.30-1 (`https://calculator.magma-maths.org/execute`, 2026-12-30).

## Summary

* **The trigger:**
  1. Calling `SocleLayers(M)` on **any nonzero finite-dimensional module**
     `M::ModRng` (including `ModRng`, `ModGrp`, and `ModAlgBas`, even a
     1-dimensional simple module or a semisimple module).
  2. Calling `RadicalLayers(M)` on **any non-semisimple module**
     `M::ModRng` (Loewy length $\ge 2$, i.e. $\operatorname{rad}(M) \ne 0$,
     across `ModRng`, `ModGrp`, and `ModAlgBas`).
* **What goes wrong:** both intrinsics abort with a runtime type error
  inside Magma's own standard package file
  `package/Module/ModRng/modblock.m`:
  * `SocleLayers` (line 16, col 12):
    ```text
    >> B1:=[ Image(f,x): x in Basis(S)];
                  ^
    Runtime error in 'Image': Bad argument types
    Argument types given: Map[ModGrp, ModGrp], ModGrpElt[FldFin]
    ```
    (likewise `Map[ModRng, ModRng], ModRngElt[FldFin]` and
    `Map[ModAlgBas, ModAlgBas], ModAlgBasElt[FldFin]`).
  * `RadicalLayers` (line 70, col 21):
    ```text
    >>    Append(~B, [Image(Ma[i-1],x): x in Ba ]);
                           ^
    Runtime error in 'Image': Bad argument types
    Argument types given: Map[ModGrp, ModGrp], ModGrpElt[FldFin]
    ```
    (likewise on `ModRng` and `ModAlgBas`).
* **Required behaviour:** per Magma V2.30-1's own intrinsic docstrings
  (`ListSignatures(RadicalLayers, ModRng)` and
  `ListSignatures(SocleLayers, ModRng)`):
  * `RadicalLayers(M::ModRng) -> SeqEnum, ModMatFld` must return the list of
    dimensions of the Jacobson radical powers together with a basis matrix
    adapted to the radical filtration.
  * `SocleLayers(M::ModRng) -> SeqEnum, ModMatFld` must return the list of
    dimensions of the socle layers together with a basis matrix adapted to
    the socle filtration.

## Environment

* **Magma:** V2.30-1 (public University of Sydney Magma Online Calculator,
  `https://calculator.magma-maths.org/execute`, commit
  `786ac43a38b201de37903ff4b3e3403002b05f3b`).

## Where it happens

Reproducer: [repro.m](repro.m).

```text
=== 1. ModAlgBas: ProjectiveModule(BasicAlgebra(C_2, GF(2)), 1) ===
RadicalLayers(P) CRASH:
In file "/opt/magma/current/package/Module/ModRng/modblock.m", line 70, column 21:
>>    Append(~B, [Image(Ma[i-1],x): x in Ba ]);
                       ^
Runtime error in 'Image': Bad argument types
Argument types given: Map[ModAlgBas, ModAlgBas], ModAlgBasElt[FldFin]

SocleLayers(P) CRASH:
In file "/opt/magma/current/package/Module/ModRng/modblock.m", line 16, column 12:
>> B1:=[ Image(f,x): x in Basis(S)];
              ^
Runtime error in 'Image': Bad argument types
Argument types given: Map[ModAlgBas, ModAlgBas], ModAlgBasElt[FldFin]

=== 2. ModGrp: PermutationModule(CyclicGroup(2), GF(2)) ===
RadicalLayers(MG) CRASH:
In file "/opt/magma/current/package/Module/ModRng/modblock.m", line 70, column 21:
Runtime error in 'Image': Bad argument types
Argument types given: Map[ModGrp, ModGrp], ModGrpElt[FldFin]

SocleLayers(MG) CRASH:
In file "/opt/magma/current/package/Module/ModRng/modblock.m", line 16, column 12:
Runtime error in 'Image': Bad argument types
Argument types given: Map[ModGrp, ModGrp], ModGrpElt[FldFin]

=== 3. ModRng: RModule(MatrixAlgebra<GF(2), 2 | [1,1,0,1]>) ===
RadicalLayers(MA) CRASH:
In file "/opt/magma/current/package/Module/ModRng/modblock.m", line 70, column 21:
Runtime error in 'Image': Bad argument types
Argument types given: Map[ModRng, ModRng], ModRngElt[FldFin]

SocleLayers(MA) CRASH:
In file "/opt/magma/current/package/Module/ModRng/modblock.m", line 16, column 12:
Runtime error in 'Image': Bad argument types
Argument types given: Map[ModRng, ModRng], ModRngElt[FldFin]

=== 4. Simple / Semisimple modules (Loewy length 1) ===
RadicalLayers(SimpleModule(B, 1)) -> [ 1, 0 ], [1]       (loop i >= 2 skipped)
SocleLayers(SimpleModule(B, 1))   -> CRASH at modblock.m:16
RadicalLayers(PermutationModule(C_2, GF(3))) -> [ 2, 0 ] (loop i >= 2 skipped)
SocleLayers(PermutationModule(C_2, GF(3)))   -> CRASH at modblock.m:16
```

## The cause

In `package/Module/ModRng/modblock.m`:

* `Socle(M)` and `JacobsonRadical(M)` return `(S, f)` where `f` is an
  inclusion `Map` (`Map[ModRng, ModRng]`, `Map[ModGrp, ModGrp]`, or
  `Map[ModAlgBas, ModAlgBas]`), and each `x in Basis(S)` is a module element
  (`ModRngElt`, `ModGrpElt`, or `ModAlgBasElt`).
* In Magma, `Image(f, x)` does not have a signature accepting `(Map, ModRngElt)`
  (unlike function application `f(x)` or `x @ f`; directly verified in
  [repro.m](repro.m): `f(Basis(S1)[1])` succeeds and returns `MA: (0 1)`,
  whereas `Image(f, Basis(S1)[1])` fails with `Bad argument types`).
* Because `SocleLayers` executes `B1 := [ Image(f, x) : x in Basis(S) ];` on
  the very first layer (line 16), it fails on every nonzero module (only the
  0-dimensional module succeeds because `Basis(S)` is empty).
* Because `RadicalLayers` executes
  `Append(~B, [ Image(Ma[i-1], x) : x in Ba ]);` for radical layers `i >= 2`
  (line 70), it succeeds accidentally on zero or semisimple modules and fails
  on every module with nontrivial Jacobson radical.

## Suggested fix

In `package/Module/ModRng/modblock.m`:

1. On line 16 (`SocleLayers`), replace `Image(f, x)` with `f(x)` (or `x @ f`).
2. On line 70 (`RadicalLayers`), replace `Image(Ma[i-1], x)` with
   `Ma[i-1](x)` (or `x @ Ma[i-1]`), and audit any remaining `Image(map, elt)`
   calls in the same file.

## How Rune met it

While cross-checking Rune's basic-algebra radical filtration and Ext
computations ([basic_alg.sml](../../../../../lib/math/ncalg/basic_alg.sml))
against live Magma V2.30-1 (`p2.basicalg.f2c2_nakayama` in
[pillar2.json](../../../../../tests/external/magma/queries/pillar2.json)),
`RadicalLayers(ProjectiveModule(BasicAlgebra(CyclicGroup(GrpPC, 2), GF(2)), 1))`
immediately aborted at `modblock.m:70`, which in turn exposed the sibling crash
in `SocleLayers` at `modblock.m:16` across all `ModRng`, `ModGrp`, and
`ModAlgBas` modules.
