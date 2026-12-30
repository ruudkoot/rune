# signature NAG_F08

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F08**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 60 of 60 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f08\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f08_sig.sml) |

## Synopsis

```sml
signature NAG_F08
structure NagF08 :> NAG_F08
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF08`](../str/NagF08.md) | NAG Mark 31.1 Chapter F08 compatibility facade. | [lib/compat/nag/linalg/nag\_f08.sml](../../../../../lib/compat/nag/linalg/nag_f08.sml) |

NAG Mark 31.1 Chapter `F08` LAPACK least squares, GQR/GRQ, GSVD, banded/
tridiagonal/subset symmetric EVD, ordered Schur/QZ, and condition numbers
compatibility facade.

**Equivalents** NAG Mark 31.1 `F08` ([`f08ae`](#val-f08ae)\-[`f08yb`](#val-f08yb), [`f08va`](#val-f08va) `dggsvd3`,
[`f08za`](#val-f08za) `dgglse`, [`f08zb`](#val-f08zb) `dggglm`, [`f08ha`](#val-f08ha) `dsbev`, [`f08jc`](#val-f08jc) `dstevr`,
[`f08fc`](#val-f08fc) `dsyevr`, [`f08qa`](#val-f08qa) `dtrsen`, [`f08ya`](#val-f08ya) `dtgsen`, [`f08qb`](#val-f08qb) `dtrsna`);
[`Lapack`](../../../tensor/str/Lapack.md).

## Contents

[QR / LQ / RQ / GQR / GRQ / Constrained LS / GSVD](#qr--lq--rq--gqr--grq--constrained-ls--gsvd) &middot;
[Banded, Tridiagonal &amp; Subset Symmetric EVD](#banded-tridiagonal--subset-symmetric-evd) &middot;
[Non-Symmetric Schur/QZ, Reordering, Condition &amp; QR Updates](#non-symmetric-schurqz-reordering-condition--qr-updates)

## Interface

<pre>
signature NAG_F08 =
sig
  type <a href="#type-uplo">uplo</a> = Lapack.uplo
  type <a href="#type-qr_mode">qr_mode</a> = Lapack.qr_mode
  type <a href="#type-svd_mode">svd_mode</a> = Lapack.svd_mode
  type <a href="#type-svd_algo">svd_algo</a> = Lapack.svd_algo
  type <a href="#type-eig_range">eig_range</a> = Lapack.eig_range
  type 'a <a href="#type-sym_banded">sym_banded</a> = 'a Blas.sym_banded
  val <a href="#val-f08ae">f08ae</a> : {<a href="#fld-f08ae.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, r : 'a Tensor.t}
  val <a href="#val-nag_dgeqrf">nag_dgeqrf</a> : {<a href="#fld-nag_dgeqrf.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, r : 'a Tensor.t}
  val <a href="#val-f08be">f08be</a> : {<a href="#fld-f08be.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
  val <a href="#val-nag_dgeqp3">nag_dgeqp3</a> : {<a href="#fld-nag_dgeqp3.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
  val <a href="#val-f08ah">f08ah</a> : {<a href="#fld-f08ah.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {l : 'a Tensor.t, q : 'a Tensor.t}
  val <a href="#val-nag_dgelqf">nag_dgelqf</a> : {<a href="#fld-nag_dgelqf.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {l : 'a Tensor.t, q : 'a Tensor.t}
  val <a href="#val-f08aj">f08aj</a> : {<a href="#fld-f08aj.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {r : 'a Tensor.t, q : 'a Tensor.t}
  val <a href="#val-nag_dgerqf">nag_dgerqf</a> : {<a href="#fld-nag_dgerqf.mode">mode</a> : qr_mode} -&gt; 'a Tensor.t -&gt; {r : 'a Tensor.t, q : 'a Tensor.t}
  val <a href="#val-f08ze">f08ze</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-f08ze.q">q</a> : 'a Tensor.t, <a href="#fld-f08ze.r">r</a> : 'a Tensor.t, <a href="#fld-f08ze.z">z</a> : 'a Tensor.t, <a href="#fld-f08ze.t">t</a> : 'a Tensor.t}
  val <a href="#val-nag_dggqrf">nag_dggqrf</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-nag_dggqrf.q">q</a> : 'a Tensor.t, <a href="#fld-nag_dggqrf.r">r</a> : 'a Tensor.t, <a href="#fld-nag_dggqrf.z">z</a> : 'a Tensor.t, <a href="#fld-nag_dggqrf.t">t</a> : 'a Tensor.t}
  val <a href="#val-f08zh">f08zh</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-f08zh.r">r</a> : 'a Tensor.t, <a href="#fld-f08zh.q">q</a> : 'a Tensor.t, <a href="#fld-f08zh.z">z</a> : 'a Tensor.t, <a href="#fld-f08zh.t">t</a> : 'a Tensor.t}
  val <a href="#val-nag_dggrqf">nag_dggrqf</a> : 'a Tensor.t * 'a Tensor.t -&gt; {<a href="#fld-nag_dggrqf.r">r</a> : 'a Tensor.t, <a href="#fld-nag_dggrqf.q">q</a> : 'a Tensor.t, <a href="#fld-nag_dggrqf.z">z</a> : 'a Tensor.t, <a href="#fld-nag_dggrqf.t">t</a> : 'a Tensor.t}
  val <a href="#val-f08za">f08za</a> : {<a href="#fld-f08za.a">a</a> : 'a Tensor.t, <a href="#fld-f08za.b">b</a> : 'a Tensor.t, <a href="#fld-f08za.c">c</a> : 'a Tensor.t, <a href="#fld-f08za.d">d</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-nag_dgglse">nag_dgglse</a> : {<a href="#fld-nag_dgglse.a">a</a> : 'a Tensor.t, <a href="#fld-nag_dgglse.b">b</a> : 'a Tensor.t, <a href="#fld-nag_dgglse.c">c</a> : 'a Tensor.t, <a href="#fld-nag_dgglse.d">d</a> : 'a Tensor.t} -&gt; 'a Tensor.t
  val <a href="#val-f08zb">f08zb</a> : {<a href="#fld-f08zb.a">a</a> : 'a Tensor.t, <a href="#fld-f08zb.b">b</a> : 'a Tensor.t, <a href="#fld-f08zb.d">d</a> : 'a Tensor.t} -&gt; {x : 'a Tensor.t, y : 'a Tensor.t}
  val <a href="#val-nag_dggglm">nag_dggglm</a> : {<a href="#fld-nag_dggglm.a">a</a> : 'a Tensor.t, <a href="#fld-nag_dggglm.b">b</a> : 'a Tensor.t, <a href="#fld-nag_dggglm.d">d</a> : 'a Tensor.t} -&gt; {x : 'a Tensor.t, y : 'a Tensor.t}
  val <a href="#val-f08va">f08va</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-f08va.u">u</a> : Tensor.f64, <a href="#fld-f08va.v">v</a> : Tensor.f64, <a href="#fld-f08va.q">q</a> : Tensor.f64,
    <a href="#fld-f08va.c">c</a> : Tensor.f64, <a href="#fld-f08va.s">s</a> : Tensor.f64, <a href="#fld-f08va.r">r</a> : Tensor.f64,
    <a href="#fld-f08va.k">k</a> : int, <a href="#fld-f08va.l">l</a> : int
  }
  val <a href="#val-nag_dggsvd3">nag_dggsvd3</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-nag_dggsvd3.u">u</a> : Tensor.f64, <a href="#fld-nag_dggsvd3.v">v</a> : Tensor.f64, <a href="#fld-nag_dggsvd3.q">q</a> : Tensor.f64,
    <a href="#fld-nag_dggsvd3.c">c</a> : Tensor.f64, <a href="#fld-nag_dggsvd3.s">s</a> : Tensor.f64, <a href="#fld-nag_dggsvd3.r">r</a> : Tensor.f64,
    <a href="#fld-nag_dggsvd3.k">k</a> : int, <a href="#fld-nag_dggsvd3.l">l</a> : int
  }
  val <a href="#val-f08kb">f08kb</a> : {<a href="#fld-f08kb.mode">mode</a> : svd_mode, <a href="#fld-f08kb.algo">algo</a> : svd_algo} -&gt; 'a Tensor.t -&gt; {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
  val <a href="#val-nag_dgesvd">nag_dgesvd</a> : {<a href="#fld-nag_dgesvd.mode">mode</a> : svd_mode, <a href="#fld-nag_dgesvd.algo">algo</a> : svd_algo} -&gt; 'a Tensor.t -&gt; {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
  val <a href="#val-f08fa">f08fa</a> : {<a href="#fld-f08fa.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-nag_dsyev">nag_dsyev</a> : {<a href="#fld-nag_dsyev.uplo">uplo</a> : uplo} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-f08fb">f08fb</a> : {<a href="#fld-f08fb.uplo">uplo</a> : uplo, <a href="#fld-f08fb.range">range</a> : eig_range, <a href="#fld-f08fb.abstol">abstol</a> : real option} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-nag_dsyevx">nag_dsyevx</a> : {<a href="#fld-nag_dsyevx.uplo">uplo</a> : uplo, <a href="#fld-nag_dsyevx.range">range</a> : eig_range, <a href="#fld-nag_dsyevx.abstol">abstol</a> : real option} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-f08fc">f08fc</a> : {<a href="#fld-f08fc.uplo">uplo</a> : uplo, <a href="#fld-f08fc.range">range</a> : eig_range, <a href="#fld-f08fc.abstol">abstol</a> : real option} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-nag_dsyevr">nag_dsyevr</a> : {<a href="#fld-nag_dsyevr.uplo">uplo</a> : uplo, <a href="#fld-nag_dsyevr.range">range</a> : eig_range, <a href="#fld-nag_dsyevr.abstol">abstol</a> : real option} -&gt; 'a Tensor.t -&gt; {values : Tensor.f64, vectors : 'a Tensor.t}
  val <a href="#val-f08ha">f08ha</a> : 'a sym_banded -&gt; {<a href="#fld-f08ha.values">values</a> : Tensor.f64, <a href="#fld-f08ha.vectors">vectors</a> : 'a Tensor.t}
  val <a href="#val-nag_dsbev">nag_dsbev</a> : 'a sym_banded -&gt; {<a href="#fld-nag_dsbev.values">values</a> : Tensor.f64, <a href="#fld-nag_dsbev.vectors">vectors</a> : 'a Tensor.t}
  val <a href="#val-f08jc">f08jc</a> : {<a href="#fld-f08jc.range">range</a> : eig_range, <a href="#fld-f08jc.abstol">abstol</a> : real option} -&gt; {diag : Tensor.f64, offDiag : Tensor.f64} -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-nag_dstevr">nag_dstevr</a> : {<a href="#fld-nag_dstevr.range">range</a> : eig_range, <a href="#fld-nag_dstevr.abstol">abstol</a> : real option} -&gt; {diag : Tensor.f64, offDiag : Tensor.f64} -&gt; {values : Tensor.f64, vectors : Tensor.f64}
  val <a href="#val-f08pa">f08pa</a> : Tensor.f64 -&gt; {<a href="#fld-f08pa.t">t</a> : Tensor.f64, <a href="#fld-f08pa.z">z</a> : Tensor.f64, <a href="#fld-f08pa.values">values</a> : Tensor.c128}
  val <a href="#val-nag_dgees">nag_dgees</a> : Tensor.f64 -&gt; {<a href="#fld-nag_dgees.t">t</a> : Tensor.f64, <a href="#fld-nag_dgees.z">z</a> : Tensor.f64, <a href="#fld-nag_dgees.values">values</a> : Tensor.c128}
  val <a href="#val-f08na">f08na</a> : Tensor.f64 -&gt; {<a href="#fld-f08na.values">values</a> : Tensor.c128, <a href="#fld-f08na.leftvectors">leftVectors</a> : Tensor.c128, <a href="#fld-f08na.rightvectors">rightVectors</a> : Tensor.c128}
  val <a href="#val-nag_dgeev">nag_dgeev</a> : Tensor.f64 -&gt; {<a href="#fld-nag_dgeev.values">values</a> : Tensor.c128, <a href="#fld-nag_dgeev.leftvectors">leftVectors</a> : Tensor.c128, <a href="#fld-nag_dgeev.rightvectors">rightVectors</a> : Tensor.c128}
  val <a href="#val-f08qa">f08qa</a> : {<a href="#fld-f08qa.t">t</a> : Tensor.f64, <a href="#fld-f08qa.z">z</a> : Tensor.f64, <a href="#fld-f08qa.select">select</a> : TensorDtype.complex128 -&gt; bool} -&gt; {
    t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real
  }
  val <a href="#val-nag_dtrsen">nag_dtrsen</a> : {<a href="#fld-nag_dtrsen.t">t</a> : Tensor.f64, <a href="#fld-nag_dtrsen.z">z</a> : Tensor.f64, <a href="#fld-nag_dtrsen.select">select</a> : TensorDtype.complex128 -&gt; bool} -&gt; {
    t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real
  }
  val <a href="#val-f08ua">f08ua</a> : {<a href="#fld-f08ua.t">t</a> : Tensor.c128, <a href="#fld-f08ua.z">z</a> : Tensor.c128, <a href="#fld-f08ua.select">select</a> : TensorDtype.complex128 -&gt; bool} -&gt; {
    t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real
  }
  val <a href="#val-nag_ztrsen">nag_ztrsen</a> : {<a href="#fld-nag_ztrsen.t">t</a> : Tensor.c128, <a href="#fld-nag_ztrsen.z">z</a> : Tensor.c128, <a href="#fld-nag_ztrsen.select">select</a> : TensorDtype.complex128 -&gt; bool} -&gt; {
    t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real
  }
  val <a href="#val-f08qb">f08qb</a> : {<a href="#fld-f08qb.t">t</a> : Tensor.f64, <a href="#fld-f08qb.z">z</a> : Tensor.f64} -&gt; {s : Tensor.f64, sep : Tensor.f64}
  val <a href="#val-nag_dtrsna">nag_dtrsna</a> : {<a href="#fld-nag_dtrsna.t">t</a> : Tensor.f64, <a href="#fld-nag_dtrsna.z">z</a> : Tensor.f64} -&gt; {s : Tensor.f64, sep : Tensor.f64}
  val <a href="#val-f08ub">f08ub</a> : {<a href="#fld-f08ub.t">t</a> : Tensor.c128, <a href="#fld-f08ub.z">z</a> : Tensor.c128} -&gt; {s : Tensor.f64, sep : Tensor.f64}
  val <a href="#val-nag_ztrsna">nag_ztrsna</a> : {<a href="#fld-nag_ztrsna.t">t</a> : Tensor.c128, <a href="#fld-nag_ztrsna.z">z</a> : Tensor.c128} -&gt; {s : Tensor.f64, sep : Tensor.f64}
  val <a href="#val-f08wa">f08wa</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-f08wa.aa">aa</a> : Tensor.f64, <a href="#fld-f08wa.bb">bb</a> : Tensor.f64, <a href="#fld-f08wa.q">q</a> : Tensor.f64, <a href="#fld-f08wa.z">z</a> : Tensor.f64,
    <a href="#fld-f08wa.alpha">alpha</a> : Tensor.c128, <a href="#fld-f08wa.beta">beta</a> : Tensor.f64
  }
  val <a href="#val-nag_dgges">nag_dgges</a> : Tensor.f64 * Tensor.f64 -&gt; {
    <a href="#fld-nag_dgges.aa">aa</a> : Tensor.f64, <a href="#fld-nag_dgges.bb">bb</a> : Tensor.f64, <a href="#fld-nag_dgges.q">q</a> : Tensor.f64, <a href="#fld-nag_dgges.z">z</a> : Tensor.f64,
    <a href="#fld-nag_dgges.alpha">alpha</a> : Tensor.c128, <a href="#fld-nag_dgges.beta">beta</a> : Tensor.f64
  }
  val <a href="#val-f08ya">f08ya</a> : {<a href="#fld-f08ya.aa">aa</a> : Tensor.f64, <a href="#fld-f08ya.bb">bb</a> : Tensor.f64, <a href="#fld-f08ya.q">q</a> : Tensor.f64, <a href="#fld-f08ya.z">z</a> : Tensor.f64,
               <a href="#fld-f08ya.select">select</a> : TensorDtype.complex128 * real -&gt; bool} -&gt; {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
  }
  val <a href="#val-nag_dtgsen">nag_dtgsen</a> : {<a href="#fld-nag_dtgsen.aa">aa</a> : Tensor.f64, <a href="#fld-nag_dtgsen.bb">bb</a> : Tensor.f64, <a href="#fld-nag_dtgsen.q">q</a> : Tensor.f64, <a href="#fld-nag_dtgsen.z">z</a> : Tensor.f64,
                    <a href="#fld-nag_dtgsen.select">select</a> : TensorDtype.complex128 * real -&gt; bool} -&gt; {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
  }
  val <a href="#val-f08yb">f08yb</a> : {<a href="#fld-f08yb.aa">aa</a> : Tensor.c128, <a href="#fld-f08yb.bb">bb</a> : Tensor.c128, <a href="#fld-f08yb.q">q</a> : Tensor.c128, <a href="#fld-f08yb.z">z</a> : Tensor.c128,
               <a href="#fld-f08yb.select">select</a> : TensorDtype.complex128 * TensorDtype.complex128 -&gt; bool} -&gt; {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
  }
  val <a href="#val-nag_ztgsen">nag_ztgsen</a> : {<a href="#fld-nag_ztgsen.aa">aa</a> : Tensor.c128, <a href="#fld-nag_ztgsen.bb">bb</a> : Tensor.c128, <a href="#fld-nag_ztgsen.q">q</a> : Tensor.c128, <a href="#fld-nag_ztgsen.z">z</a> : Tensor.c128,
                    <a href="#fld-nag_ztgsen.select">select</a> : TensorDtype.complex128 * TensorDtype.complex128 -&gt; bool} -&gt; {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
  }
  val <a href="#val-f08qu">f08qu</a> : {<a href="#fld-f08qu.q">q</a> : Tensor.f64, <a href="#fld-f08qu.r">r</a> : Tensor.f64, <a href="#fld-f08qu.u">u</a> : Tensor.f64, <a href="#fld-f08qu.v">v</a> : Tensor.f64} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-nag_qr_update">nag_qr_update</a> : {<a href="#fld-nag_qr_update.q">q</a> : Tensor.f64, <a href="#fld-nag_qr_update.r">r</a> : Tensor.f64, <a href="#fld-nag_qr_update.u">u</a> : Tensor.f64, <a href="#fld-nag_qr_update.v">v</a> : Tensor.f64} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-f08qi">f08qi</a> : {<a href="#fld-f08qi.q">q</a> : Tensor.f64, <a href="#fld-f08qi.r">r</a> : Tensor.f64, <a href="#fld-f08qi.col">col</a> : int, <a href="#fld-f08qi.v">v</a> : Tensor.f64} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-nag_qr_insert_col">nag_qr_insert_col</a> : {<a href="#fld-nag_qr_insert_col.q">q</a> : Tensor.f64, <a href="#fld-nag_qr_insert_col.r">r</a> : Tensor.f64, <a href="#fld-nag_qr_insert_col.col">col</a> : int, <a href="#fld-nag_qr_insert_col.v">v</a> : Tensor.f64} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-f08qd">f08qd</a> : {<a href="#fld-f08qd.q">q</a> : Tensor.f64, <a href="#fld-f08qd.r">r</a> : Tensor.f64, <a href="#fld-f08qd.col">col</a> : int} -&gt; {q : Tensor.f64, r : Tensor.f64}
  val <a href="#val-nag_qr_delete_col">nag_qr_delete_col</a> : {<a href="#fld-nag_qr_delete_col.q">q</a> : Tensor.f64, <a href="#fld-nag_qr_delete_col.r">r</a> : Tensor.f64, <a href="#fld-nag_qr_delete_col.col">col</a> : int} -&gt; {q : Tensor.f64, r : Tensor.f64}
end
</pre>

### <a name="type-uplo"></a>`uplo`

```sml
type uplo = Lapack.uplo
```

Triangle selector ([`Lapack.uplo`](../../../tensor/sig/LAPACK.md#type-uplo)).

### <a name="type-qr_mode"></a>`qr_mode`

```sml
type qr_mode = Lapack.qr_mode
```

QR output mode ([`Lapack.qr_mode`](../../../tensor/sig/LAPACK.md#type-qr_mode)).

### <a name="type-svd_mode"></a>`svd_mode`

```sml
type svd_mode = Lapack.svd_mode
```

SVD output mode ([`Lapack.svd_mode`](../../../tensor/sig/LAPACK.md#type-svd_mode)).

### <a name="type-svd_algo"></a>`svd_algo`

```sml
type svd_algo = Lapack.svd_algo
```

SVD algorithm selector ([`Lapack.svd_algo`](../../../tensor/sig/LAPACK.md#type-svd_algo)).

### <a name="type-eig_range"></a>`eig_range`

```sml
type eig_range = Lapack.eig_range
```

Symmetric eigenvalue subset range ([`Lapack.eig_range`](../../../tensor/sig/LAPACK.md#type-eig_range)).

### <a name="type-sym_banded"></a>`sym_banded`

```sml
type 'a sym_banded = 'a Blas.sym_banded
```

Symmetric/Hermitian banded matrix ([`Blas.sym_banded`](../../../tensor/sig/BLAS.md#type-sym_banded)).

## QR / LQ / RQ / GQR / GRQ / Constrained LS / GSVD

### <a name="val-f08ae"></a>`f08ae`

```sml
val f08ae : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}
```

`f08ae {mode} a` computes Householder QR factorization `A = Q @ R`.

**Equivalents** NAG [`f08ae`](#val-f08ae) ([`nag_dgeqrf`](#val-nag_dgeqrf)); [`Lapack.qr`](../../../tensor/sig/LAPACK.md#val-qr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ae.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-nag_dgeqrf"></a>`nag_dgeqrf`

```sml
val nag_dgeqrf : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}
```

`nag_dgeqrf {mode} a` computes QR factorization ([`f08ae`](#val-f08ae)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgeqrf.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-f08be"></a>`f08be`

```sml
val f08be : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
```

`f08be {mode} a` computes column-pivoted QR factorization.

**Equivalents** NAG [`f08be`](#val-f08be) ([`nag_dgeqp3`](#val-nag_dgeqp3)); [`Lapack.qrPivoted`](../../../tensor/sig/LAPACK.md#val-qrpivoted).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08be.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-nag_dgeqp3"></a>`nag_dgeqp3`

```sml
val nag_dgeqp3 : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}
```

`nag_dgeqp3 {mode} a` computes column-pivoted QR ([`f08be`](#val-f08be)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgeqp3.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-f08ah"></a>`f08ah`

```sml
val f08ah : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}
```

`f08ah {mode} a` computes LQ factorization `A = L @ Q`.

**Equivalents** NAG [`f08ah`](#val-f08ah) ([`nag_dgelqf`](#val-nag_dgelqf)); [`Lapack.lq`](../../../tensor/sig/LAPACK.md#val-lq).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ah.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-nag_dgelqf"></a>`nag_dgelqf`

```sml
val nag_dgelqf : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}
```

`nag_dgelqf {mode} a` computes LQ factorization ([`f08ah`](#val-f08ah)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgelqf.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-f08aj"></a>`f08aj`

```sml
val f08aj : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}
```

`f08aj {mode} a` computes RQ factorization `A = R @ Q`.

**Equivalents** NAG [`f08aj`](#val-f08aj) ([`nag_dgerqf`](#val-nag_dgerqf)); [`Lapack.rq`](../../../tensor/sig/LAPACK.md#val-rq).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08aj.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-nag_dgerqf"></a>`nag_dgerqf`

```sml
val nag_dgerqf : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}
```

`nag_dgerqf {mode} a` computes RQ factorization ([`f08aj`](#val-f08aj)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgerqf.mode"></a>`mode` | `qr_mode` |  |

### <a name="val-f08ze"></a>`f08ze`

```sml
val f08ze : 'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}
```

`f08ze (a, b)` computes generalized QR factorization of `(a, b)`.

**Equivalents** NAG [`f08ze`](#val-f08ze) ([`nag_dggqrf`](#val-nag_dggqrf)); [`Lapack.gqr`](../../../tensor/sig/LAPACK.md#val-gqr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ze.q"></a>`q` | `'a Tensor.t` |  |
| <a name="fld-f08ze.r"></a>`r` | `'a Tensor.t` |  |
| <a name="fld-f08ze.z"></a>`z` | `'a Tensor.t` |  |
| <a name="fld-f08ze.t"></a>`t` | `'a Tensor.t` |  |

### <a name="val-nag_dggqrf"></a>`nag_dggqrf`

```sml
val nag_dggqrf : 'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}
```

`nag_dggqrf (a, b)` computes generalized QR ([`f08ze`](#val-f08ze)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dggqrf.q"></a>`q` | `'a Tensor.t` |  |
| <a name="fld-nag_dggqrf.r"></a>`r` | `'a Tensor.t` |  |
| <a name="fld-nag_dggqrf.z"></a>`z` | `'a Tensor.t` |  |
| <a name="fld-nag_dggqrf.t"></a>`t` | `'a Tensor.t` |  |

### <a name="val-f08zh"></a>`f08zh`

```sml
val f08zh : 'a Tensor.t * 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}
```

`f08zh (a, b)` computes generalized RQ factorization of `(a, b)`.

**Equivalents** NAG [`f08zh`](#val-f08zh) ([`nag_dggrqf`](#val-nag_dggrqf)); [`Lapack.grq`](../../../tensor/sig/LAPACK.md#val-grq).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08zh.r"></a>`r` | `'a Tensor.t` |  |
| <a name="fld-f08zh.q"></a>`q` | `'a Tensor.t` |  |
| <a name="fld-f08zh.z"></a>`z` | `'a Tensor.t` |  |
| <a name="fld-f08zh.t"></a>`t` | `'a Tensor.t` |  |

### <a name="val-nag_dggrqf"></a>`nag_dggrqf`

```sml
val nag_dggrqf : 'a Tensor.t * 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}
```

`nag_dggrqf (a, b)` computes generalized RQ ([`f08zh`](#val-f08zh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dggrqf.r"></a>`r` | `'a Tensor.t` |  |
| <a name="fld-nag_dggrqf.q"></a>`q` | `'a Tensor.t` |  |
| <a name="fld-nag_dggrqf.z"></a>`z` | `'a Tensor.t` |  |
| <a name="fld-nag_dggrqf.t"></a>`t` | `'a Tensor.t` |  |

### <a name="val-f08za"></a>`f08za`

```sml
val f08za : {a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t
```

`f08za args` solves equality-constrained least squares `min ||A x - c||_2` s.t. `B x = d`.

**Equivalents** NAG [`f08za`](#val-f08za) ([`nag_dgglse`](#val-nag_dgglse)); [`Lapack.gglse`](../../../tensor/sig/LAPACK.md#val-gglse).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08za.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-f08za.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f08za.c"></a>`c` | `'a Tensor.t` |  |
| <a name="fld-f08za.d"></a>`d` | `'a Tensor.t` |  |

### <a name="val-nag_dgglse"></a>`nag_dgglse`

```sml
val nag_dgglse : {a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t
```

`nag_dgglse args` solves equality-constrained LS ([`f08za`](#val-f08za)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgglse.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-nag_dgglse.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_dgglse.c"></a>`c` | `'a Tensor.t` |  |
| <a name="fld-nag_dgglse.d"></a>`d` | `'a Tensor.t` |  |

### <a name="val-f08zb"></a>`f08zb`

```sml
val f08zb : {a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}
```

`f08zb args` solves general Gauss-Markov linear model `min ||y||_2` s.t. `d = A x + B y`.

**Equivalents** NAG [`f08zb`](#val-f08zb) ([`nag_dggglm`](#val-nag_dggglm)); [`Lapack.ggglm`](../../../tensor/sig/LAPACK.md#val-ggglm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08zb.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-f08zb.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-f08zb.d"></a>`d` | `'a Tensor.t` |  |

### <a name="val-nag_dggglm"></a>`nag_dggglm`

```sml
val nag_dggglm : {a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}
```

`nag_dggglm args` solves Gauss-Markov linear model ([`f08zb`](#val-f08zb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dggglm.a"></a>`a` | `'a Tensor.t` |  |
| <a name="fld-nag_dggglm.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-nag_dggglm.d"></a>`d` | `'a Tensor.t` |  |

### <a name="val-f08va"></a>`f08va`

```sml
val f08va : Tensor.f64 * Tensor.f64 -> {
  u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
  c : Tensor.f64, s : Tensor.f64, r : Tensor.f64,
  k : int, l : int
}
```

`f08va (a, b)` computes generalized SVD `ggsvd3` of real matrix pair `(a, b)`.

**Equivalents** NAG [`f08va`](#val-f08va) ([`nag_dggsvd3`](#val-nag_dggsvd3)); [`Lapack.ggsvd3`](../../../tensor/sig/LAPACK.md#val-ggsvd3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08va.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-f08va.v"></a>`v` | `Tensor.f64` |  |
| <a name="fld-f08va.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f08va.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-f08va.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-f08va.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f08va.k"></a>`k` | `int` |  |
| <a name="fld-f08va.l"></a>`l` | `int` |  |

### <a name="val-nag_dggsvd3"></a>`nag_dggsvd3`

```sml
val nag_dggsvd3 : Tensor.f64 * Tensor.f64 -> {
  u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
  c : Tensor.f64, s : Tensor.f64, r : Tensor.f64,
  k : int, l : int
}
```

`nag_dggsvd3 (a, b)` computes generalized SVD ([`f08va`](#val-f08va)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dggsvd3.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-nag_dggsvd3.v"></a>`v` | `Tensor.f64` |  |
| <a name="fld-nag_dggsvd3.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_dggsvd3.c"></a>`c` | `Tensor.f64` |  |
| <a name="fld-nag_dggsvd3.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-nag_dggsvd3.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_dggsvd3.k"></a>`k` | `int` |  |
| <a name="fld-nag_dggsvd3.l"></a>`l` | `int` |  |

### <a name="val-f08kb"></a>`f08kb`

```sml
val f08kb : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
```

`f08kb opts a` computes singular value decomposition of `a`.

**Equivalents** NAG [`f08kb`](#val-f08kb) ([`nag_dgesvd`](#val-nag_dgesvd)); [`Lapack.svd`](../../../tensor/sig/LAPACK.md#val-svd).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08kb.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-f08kb.algo"></a>`algo` | `svd_algo` |  |

### <a name="val-nag_dgesvd"></a>`nag_dgesvd`

```sml
val nag_dgesvd : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}
```

`nag_dgesvd opts a` computes SVD ([`f08kb`](#val-f08kb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgesvd.mode"></a>`mode` | `svd_mode` |  |
| <a name="fld-nag_dgesvd.algo"></a>`algo` | `svd_algo` |  |

## Banded, Tridiagonal &amp; Subset Symmetric EVD

### <a name="val-f08fa"></a>`f08fa`

```sml
val f08fa : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`f08fa {uplo} a` computes all eigenpairs of symmetric/Hermitian `a`.

**Equivalents** NAG [`f08fa`](#val-f08fa) ([`nag_dsyev`](#val-nag_dsyev)); [`Lapack.eigh`](../../../tensor/sig/LAPACK.md#val-eigh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08fa.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-nag_dsyev"></a>`nag_dsyev`

```sml
val nag_dsyev : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`nag_dsyev {uplo} a` computes all symmetric/Hermitian eigenpairs ([`f08fa`](#val-f08fa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsyev.uplo"></a>`uplo` | `uplo` |  |

### <a name="val-f08fb"></a>`f08fb`

```sml
val f08fb : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`f08fb opts a` computes selected symmetric/Hermitian eigenpairs via `syevx`.

**Equivalents** NAG [`f08fb`](#val-f08fb) ([`nag_dsyevx`](#val-nag_dsyevx)); [`Lapack.syevx`](../../../tensor/sig/LAPACK.md#val-syevx).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08fb.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f08fb.range"></a>`range` | `eig_range` |  |
| <a name="fld-f08fb.abstol"></a>`abstol` | `real option` |  |

### <a name="val-nag_dsyevx"></a>`nag_dsyevx`

```sml
val nag_dsyevx : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`nag_dsyevx opts a` computes selected symmetric eigenpairs ([`f08fb`](#val-f08fb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsyevx.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_dsyevx.range"></a>`range` | `eig_range` |  |
| <a name="fld-nag_dsyevx.abstol"></a>`abstol` | `real option` |  |

### <a name="val-f08fc"></a>`f08fc`

```sml
val f08fc : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`f08fc opts a` computes selected symmetric/Hermitian eigenpairs via MRRR (`syevr`).

**Equivalents** NAG [`f08fc`](#val-f08fc) ([`nag_dsyevr`](#val-nag_dsyevr)); [`Lapack.syevr`](../../../tensor/sig/LAPACK.md#val-syevr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08fc.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-f08fc.range"></a>`range` | `eig_range` |  |
| <a name="fld-f08fc.abstol"></a>`abstol` | `real option` |  |

### <a name="val-nag_dsyevr"></a>`nag_dsyevr`

```sml
val nag_dsyevr : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`nag_dsyevr opts a` computes selected symmetric eigenpairs via MRRR ([`f08fc`](#val-f08fc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsyevr.uplo"></a>`uplo` | `uplo` |  |
| <a name="fld-nag_dsyevr.range"></a>`range` | `eig_range` |  |
| <a name="fld-nag_dsyevr.abstol"></a>`abstol` | `real option` |  |

### <a name="val-f08ha"></a>`f08ha`

```sml
val f08ha : 'a sym_banded -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`f08ha ab` computes all eigenpairs of symmetric/Hermitian banded matrix `ab`.

**Equivalents** NAG [`f08ha`](#val-f08ha) ([`nag_dsbev`](#val-nag_dsbev)); [`Lapack.sbev`](../../../tensor/sig/LAPACK.md#val-sbev).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ha.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-f08ha.vectors"></a>`vectors` | `'a Tensor.t` |  |

### <a name="val-nag_dsbev"></a>`nag_dsbev`

```sml
val nag_dsbev : 'a sym_banded -> {values : Tensor.f64, vectors : 'a Tensor.t}
```

`nag_dsbev ab` computes symmetric banded eigenpairs ([`f08ha`](#val-f08ha)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dsbev.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-nag_dsbev.vectors"></a>`vectors` | `'a Tensor.t` |  |

### <a name="val-f08jc"></a>`f08jc`

```sml
val f08jc : {range : eig_range, abstol : real option} -> {diag : Tensor.f64, offDiag : Tensor.f64} -> {values : Tensor.f64, vectors : Tensor.f64}
```

`f08jc opts tri` computes selected eigenpairs of symmetric tridiagonal matrix `tri`.

**Equivalents** NAG [`f08jc`](#val-f08jc) ([`nag_dstevr`](#val-nag_dstevr)); [`Lapack.stevr`](../../../tensor/sig/LAPACK.md#val-stevr).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08jc.range"></a>`range` | `eig_range` |  |
| <a name="fld-f08jc.abstol"></a>`abstol` | `real option` |  |

### <a name="val-nag_dstevr"></a>`nag_dstevr`

```sml
val nag_dstevr : {range : eig_range, abstol : real option} -> {diag : Tensor.f64, offDiag : Tensor.f64} -> {values : Tensor.f64, vectors : Tensor.f64}
```

`nag_dstevr opts tri` computes tridiagonal eigenpairs via MRRR ([`f08jc`](#val-f08jc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dstevr.range"></a>`range` | `eig_range` |  |
| <a name="fld-nag_dstevr.abstol"></a>`abstol` | `real option` |  |

## Non-Symmetric Schur/QZ, Reordering, Condition &amp; QR Updates

### <a name="val-f08pa"></a>`f08pa`

```sml
val f08pa : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}
```

`f08pa a` computes real Schur decomposition of `a`.

**Equivalents** NAG [`f08pa`](#val-f08pa) ([`nag_dgees`](#val-nag_dgees)); [`Lapack.schurReal`](../../../tensor/sig/LAPACK.md#val-schurreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08pa.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-f08pa.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-f08pa.values"></a>`values` | `Tensor.c128` |  |

### <a name="val-nag_dgees"></a>`nag_dgees`

```sml
val nag_dgees : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}
```

`nag_dgees a` computes real Schur decomposition ([`f08pa`](#val-f08pa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgees.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-nag_dgees.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nag_dgees.values"></a>`values` | `Tensor.c128` |  |

### <a name="val-f08na"></a>`f08na`

```sml
val f08na : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}
```

`f08na a` computes eigenvalues and left/right eigenvectors of real `a`.

**Equivalents** NAG [`f08na`](#val-f08na) ([`nag_dgeev`](#val-nag_dgeev)); [`Lapack.eigBoth`](../../../tensor/sig/LAPACK.md#val-eigboth).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08na.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-f08na.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-f08na.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-nag_dgeev"></a>`nag_dgeev`

```sml
val nag_dgeev : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}
```

`nag_dgeev a` computes real general eigenvalues and left/right vectors ([`f08na`](#val-f08na)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgeev.values"></a>`values` | `Tensor.c128` |  |
| <a name="fld-nag_dgeev.leftvectors"></a>`leftVectors` | `Tensor.c128` |  |
| <a name="fld-nag_dgeev.rightvectors"></a>`rightVectors` | `Tensor.c128` |  |

### <a name="val-f08qa"></a>`f08qa`

```sml
val f08qa : {t : Tensor.f64, z : Tensor.f64, select : TensorDtype.complex128 -> bool} -> {
  t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real
}
```

`f08qa args` reorders real Schur form moving selected eigenvalues first.

**Equivalents** NAG [`f08qa`](#val-f08qa) ([`nag_dtrsen`](#val-nag_dtrsen)); [`Lapack.trsenReal`](../../../tensor/sig/LAPACK.md#val-trsenreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08qa.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-f08qa.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-f08qa.select"></a>`select` | `TensorDtype.complex128 -> bool` |  |

### <a name="val-nag_dtrsen"></a>`nag_dtrsen`

```sml
val nag_dtrsen : {t : Tensor.f64, z : Tensor.f64, select : TensorDtype.complex128 -> bool} -> {
  t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real
}
```

`nag_dtrsen args` reorders real Schur form ([`f08qa`](#val-f08qa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtrsen.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-nag_dtrsen.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nag_dtrsen.select"></a>`select` | `TensorDtype.complex128 -> bool` |  |

### <a name="val-f08ua"></a>`f08ua`

```sml
val f08ua : {t : Tensor.c128, z : Tensor.c128, select : TensorDtype.complex128 -> bool} -> {
  t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real
}
```

`f08ua args` reorders complex Schur form moving selected eigenvalues first.

**Equivalents** NAG [`f08ua`](#val-f08ua) ([`nag_ztrsen`](#val-nag_ztrsen)); [`Lapack.trsenComplex`](../../../tensor/sig/LAPACK.md#val-trsencomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ua.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-f08ua.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-f08ua.select"></a>`select` | `TensorDtype.complex128 -> bool` |  |

### <a name="val-nag_ztrsen"></a>`nag_ztrsen`

```sml
val nag_ztrsen : {t : Tensor.c128, z : Tensor.c128, select : TensorDtype.complex128 -> bool} -> {
  t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real
}
```

`nag_ztrsen args` reorders complex Schur form ([`f08ua`](#val-f08ua)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ztrsen.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-nag_ztrsen.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-nag_ztrsen.select"></a>`select` | `TensorDtype.complex128 -> bool` |  |

### <a name="val-f08qb"></a>`f08qb`

```sml
val f08qb : {t : Tensor.f64, z : Tensor.f64} -> {s : Tensor.f64, sep : Tensor.f64}
```

`f08qb args` computes eigenvalue and eigenvector condition numbers for real Schur form.

**Equivalents** NAG [`f08qb`](#val-f08qb) ([`nag_dtrsna`](#val-nag_dtrsna)); [`Lapack.trsnaReal`](../../../tensor/sig/LAPACK.md#val-trsnareal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08qb.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-f08qb.z"></a>`z` | `Tensor.f64` |  |

### <a name="val-nag_dtrsna"></a>`nag_dtrsna`

```sml
val nag_dtrsna : {t : Tensor.f64, z : Tensor.f64} -> {s : Tensor.f64, sep : Tensor.f64}
```

`nag_dtrsna args` computes real Schur condition numbers ([`f08qb`](#val-f08qb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtrsna.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-nag_dtrsna.z"></a>`z` | `Tensor.f64` |  |

### <a name="val-f08ub"></a>`f08ub`

```sml
val f08ub : {t : Tensor.c128, z : Tensor.c128} -> {s : Tensor.f64, sep : Tensor.f64}
```

`f08ub args` computes eigenvalue and eigenvector condition numbers for complex Schur form.

**Equivalents** NAG [`f08ub`](#val-f08ub) ([`nag_ztrsna`](#val-nag_ztrsna)); [`Lapack.trsnaComplex`](../../../tensor/sig/LAPACK.md#val-trsnacomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ub.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-f08ub.z"></a>`z` | `Tensor.c128` |  |

### <a name="val-nag_ztrsna"></a>`nag_ztrsna`

```sml
val nag_ztrsna : {t : Tensor.c128, z : Tensor.c128} -> {s : Tensor.f64, sep : Tensor.f64}
```

`nag_ztrsna args` computes complex Schur condition numbers ([`f08ub`](#val-f08ub)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ztrsna.t"></a>`t` | `Tensor.c128` |  |
| <a name="fld-nag_ztrsna.z"></a>`z` | `Tensor.c128` |  |

### <a name="val-f08wa"></a>`f08wa`

```sml
val f08wa : Tensor.f64 * Tensor.f64 -> {
  aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
  alpha : Tensor.c128, beta : Tensor.f64
}
```

`f08wa (a, b)` computes generalized real Schur/QZ decomposition.

**Equivalents** NAG [`f08wa`](#val-f08wa) ([`nag_dgges`](#val-nag_dgges)); [`Lapack.qzReal`](../../../tensor/sig/LAPACK.md#val-qzreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08wa.aa"></a>`aa` | `Tensor.f64` |  |
| <a name="fld-f08wa.bb"></a>`bb` | `Tensor.f64` |  |
| <a name="fld-f08wa.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f08wa.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-f08wa.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-f08wa.beta"></a>`beta` | `Tensor.f64` |  |

### <a name="val-nag_dgges"></a>`nag_dgges`

```sml
val nag_dgges : Tensor.f64 * Tensor.f64 -> {
  aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
  alpha : Tensor.c128, beta : Tensor.f64
}
```

`nag_dgges (a, b)` computes real QZ decomposition ([`f08wa`](#val-f08wa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dgges.aa"></a>`aa` | `Tensor.f64` |  |
| <a name="fld-nag_dgges.bb"></a>`bb` | `Tensor.f64` |  |
| <a name="fld-nag_dgges.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_dgges.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nag_dgges.alpha"></a>`alpha` | `Tensor.c128` |  |
| <a name="fld-nag_dgges.beta"></a>`beta` | `Tensor.f64` |  |

### <a name="val-f08ya"></a>`f08ya`

```sml
val f08ya : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
             select : TensorDtype.complex128 * real -> bool} -> {
  aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
  alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
}
```

`f08ya args` reorders real QZ decomposition moving selected eigenvalue pairs first.

**Equivalents** NAG [`f08ya`](#val-f08ya) ([`nag_dtgsen`](#val-nag_dtgsen)); [`Lapack.tgsenReal`](../../../tensor/sig/LAPACK.md#val-tgsenreal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08ya.aa"></a>`aa` | `Tensor.f64` |  |
| <a name="fld-f08ya.bb"></a>`bb` | `Tensor.f64` |  |
| <a name="fld-f08ya.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f08ya.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-f08ya.select"></a>`select` | `TensorDtype.complex128 * real -> bool` |  |

### <a name="val-nag_dtgsen"></a>`nag_dtgsen`

```sml
val nag_dtgsen : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
                  select : TensorDtype.complex128 * real -> bool} -> {
  aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
  alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
}
```

`nag_dtgsen args` reorders real QZ decomposition ([`f08ya`](#val-f08ya)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_dtgsen.aa"></a>`aa` | `Tensor.f64` |  |
| <a name="fld-nag_dtgsen.bb"></a>`bb` | `Tensor.f64` |  |
| <a name="fld-nag_dtgsen.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_dtgsen.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nag_dtgsen.select"></a>`select` | `TensorDtype.complex128 * real -> bool` |  |

### <a name="val-f08yb"></a>`f08yb`

```sml
val f08yb : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
             select : TensorDtype.complex128 * TensorDtype.complex128 -> bool} -> {
  aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
  alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
}
```

`f08yb args` reorders complex QZ decomposition moving selected eigenvalue pairs first.

**Equivalents** NAG [`f08yb`](#val-f08yb) ([`nag_ztgsen`](#val-nag_ztgsen)); [`Lapack.tgsenComplex`](../../../tensor/sig/LAPACK.md#val-tgsencomplex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08yb.aa"></a>`aa` | `Tensor.c128` |  |
| <a name="fld-f08yb.bb"></a>`bb` | `Tensor.c128` |  |
| <a name="fld-f08yb.q"></a>`q` | `Tensor.c128` |  |
| <a name="fld-f08yb.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-f08yb.select"></a>`select` | `TensorDtype.complex128 * TensorDtype.complex128 -> bool` |  |

### <a name="val-nag_ztgsen"></a>`nag_ztgsen`

```sml
val nag_ztgsen : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
                  select : TensorDtype.complex128 * TensorDtype.complex128 -> bool} -> {
  aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
  alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
}
```

`nag_ztgsen args` reorders complex QZ decomposition ([`f08yb`](#val-f08yb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ztgsen.aa"></a>`aa` | `Tensor.c128` |  |
| <a name="fld-nag_ztgsen.bb"></a>`bb` | `Tensor.c128` |  |
| <a name="fld-nag_ztgsen.q"></a>`q` | `Tensor.c128` |  |
| <a name="fld-nag_ztgsen.z"></a>`z` | `Tensor.c128` |  |
| <a name="fld-nag_ztgsen.select"></a>`select` | `TensorDtype.complex128 * TensorDtype.complex128 -> bool` |  |

### <a name="val-f08qu"></a>`f08qu`

```sml
val f08qu : {q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}
```

`f08qu args` performs DGKS rank-1 QR update `Q R + u v^T`.

**Equivalents** [`Lapack.qrUpdate`](../../../tensor/sig/LAPACK.md#val-qrupdate).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08qu.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f08qu.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f08qu.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-f08qu.v"></a>`v` | `Tensor.f64` |  |

### <a name="val-nag_qr_update"></a>`nag_qr_update`

```sml
val nag_qr_update : {q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}
```

`nag_qr_update args` performs rank-1 QR update ([`f08qu`](#val-f08qu)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_qr_update.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_qr_update.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_qr_update.u"></a>`u` | `Tensor.f64` |  |
| <a name="fld-nag_qr_update.v"></a>`v` | `Tensor.f64` |  |

### <a name="val-f08qi"></a>`f08qi`

```sml
val f08qi : {q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}
```

`f08qi args` inserts column `v` at index `col` into QR factorization `(q, r)`.

**Equivalents** [`Lapack.qrInsertCol`](../../../tensor/sig/LAPACK.md#val-qrinsertcol).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08qi.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f08qi.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f08qi.col"></a>`col` | `int` |  |
| <a name="fld-f08qi.v"></a>`v` | `Tensor.f64` |  |

### <a name="val-nag_qr_insert_col"></a>`nag_qr_insert_col`

```sml
val nag_qr_insert_col : {q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}
```

`nag_qr_insert_col args` inserts a column into QR factorization ([`f08qi`](#val-f08qi)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_qr_insert_col.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_qr_insert_col.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_qr_insert_col.col"></a>`col` | `int` |  |
| <a name="fld-nag_qr_insert_col.v"></a>`v` | `Tensor.f64` |  |

### <a name="val-f08qd"></a>`f08qd`

```sml
val f08qd : {q : Tensor.f64, r : Tensor.f64, col : int} -> {q : Tensor.f64, r : Tensor.f64}
```

`f08qd args` deletes column `col` from QR factorization `(q, r)`.

**Equivalents** [`Lapack.qrDeleteCol`](../../../tensor/sig/LAPACK.md#val-qrdeletecol).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f08qd.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-f08qd.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-f08qd.col"></a>`col` | `int` |  |

### <a name="val-nag_qr_delete_col"></a>`nag_qr_delete_col`

```sml
val nag_qr_delete_col : {q : Tensor.f64, r : Tensor.f64, col : int} -> {q : Tensor.f64, r : Tensor.f64}
```

`nag_qr_delete_col args` deletes a column from QR factorization ([`f08qd`](#val-f08qd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_qr_delete_col.q"></a>`q` | `Tensor.f64` |  |
| <a name="fld-nag_qr_delete_col.r"></a>`r` | `Tensor.f64` |  |
| <a name="fld-nag_qr_delete_col.col"></a>`col` | `int` |  |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f08\_sig.sml; do not edit.</sub>
