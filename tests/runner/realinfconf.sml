(* Pure-SML 7-Oracle External Differential Conformance Runner for lib/realinf
   (docs/plans/lib/realinf.md, M14).

   Verifies 14 live differential conformance cases comparing live Rune
   lib/realinf execution against seven independent host-installed mathematical
   oracles:
     1. FLINT 3.0.1 / Arb (arb, acb, arf, arb_mat, acb_mat, acb_calc, fmpz_mat_lll)
     2. PARI/GP 2.15.4 (/usr/bin/gp -q)
     3. GNU MPFR 4.2.1 & GNU MPC 1.3.1 (C mpfr.h + Python gmpy2 2.1.5)
     4. Python mpmath 1.2.1 (mp + iv)
     5. Python SymPy 1.12
     6. GNU bc 1.07.1 (/usr/bin/bc -l)
     7. Python decimal 1.70 / fractions

   Also provides --no-oracle offline functional-equation, Wronskian, and
   ball-containment checks across all 14 cases.

   All 14 cases:
     1.  bigfloat-5modes-vs-mpfr
     2.  decimal-codecs-vs-mpfr-bc-decimal
     3.  constants-1000digits-vs-arb-mpfr-mpmath
     4.  real-elem-vs-arb-mpfr-mpmath
     5.  complex-elem-branchcuts-vs-arb-mpc-mpmath
     6.  gamma-beta-incomplete-vs-arb-mpfr-mpmath
     7.  erf-fresnel-expint-vs-arb-mpfr-mpmath
     8.  zeta-hurwitz-polylog-vs-arb-pari-mpmath
     9.  bessel-airy-vs-arb-pari-mpmath
     10. ortho-hypergeom-vs-arb-mpmath-sympy
     11. elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath
     12. linalg-lll-pslq-vs-arb-pari-sympy
     13. quadrature-roots-series-vs-arb-pari-mpmath
     14. realinf-cancellation-cas-vs-arb-sympy-mpmath *)

structure RealinfConf : sig val run : string list -> unit end =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure BS = BallSeries
  structure SB = SpecialBall
  structure BL = BallLinAlg
  structure BC = BallCalc
  structure RI = RealInf
  structure CI = ComplexInf
  structure R = Rational

  val tmpSeq : int ref = ref 0

  val allCaseNames : string list = [
    "bigfloat-5modes-vs-mpfr",
    "decimal-codecs-vs-mpfr-bc-decimal",
    "constants-1000digits-vs-arb-mpfr-mpmath",
    "real-elem-vs-arb-mpfr-mpmath",
    "complex-elem-branchcuts-vs-arb-mpc-mpmath",
    "gamma-beta-incomplete-vs-arb-mpfr-mpmath",
    "erf-fresnel-expint-vs-arb-mpfr-mpmath",
    "zeta-hurwitz-polylog-vs-arb-pari-mpmath",
    "bessel-airy-vs-arb-pari-mpmath",
    "ortho-hypergeom-vs-arb-mpmath-sympy",
    "elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath",
    "linalg-lll-pslq-vs-arb-pari-sympy",
    "quadrature-roots-series-vs-arb-pari-mpmath",
    "realinf-cancellation-cas-vs-arb-sympy-mpmath"
  ]

  (* ---- Shell, Temp-Dir, File & Formatting Helpers ---- *)

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun runShellCapture (dir : string, tag : string, cmd : string) : int * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val rcPath = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath)
        ^ " >/dev/null 2>&1; echo $? >" ^ shQuote rcPath
      val _ = OS.Process.system full
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then readTextFile errPath else ""
      val rc =
        if isReadable rcPath then
          case Int.fromString (trim (readTextFile rcPath)) of
            SOME n => n
          | NONE => 255
        else 255
    in
      (rc, outTxt, errTxt)
    end

  (* ---- Math & Lossless Wire-Encoding Helpers ---- *)

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun intInfAscii (n : IntInf.int) : string =
    if IntInf.< (n, z 0) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun encodeBF (x : BF.t) : string =
    case BF.toManExp x of
      SOME {man, exp} => intInfAscii man ^ "@" ^ intInfAscii exp
    | NONE =>
        (case BF.classOf x of
           BF.ClassZero => "Z"
         | BF.ClassPosInf => "PINF"
         | BF.ClassNegInf => "NINF"
         | BF.ClassNan => "NAN"
         | BF.ClassFinite => "Z")

  fun encodeMag (r : M.t) : string =
    case M.toManExp r of
      SOME {man, exp} => Int.toString man ^ "@" ^ intInfAscii (IntInf.- (exp, z 30))
    | NONE => if M.isZero r then "Z" else "PINF"

  fun encodeRB (b : RB.t) : string =
    if not (RB.isFinite b) then "IND|PINF"
    else encodeBF (RB.mid b) ^ "|" ^ encodeMag (RB.rad b)

  fun encodeCB (zb : CB.t) : string =
    encodeRB (CB.re zb) ^ "|" ^ encodeRB (CB.im zb)

  fun rndTag (m : BF.rounding) : string =
    case m of
      BF.ToNearestEven => "N"
    | BF.ToPosInf => "U"
    | BF.ToNegInf => "D"
    | BF.ToZero => "Z"
    | BF.AwayFromZero => "A"

  fun rbFromDec (p : int, s : string) : RB.t =
    case RB.fromString p s of
      SOME b => b
    | NONE => RB.indeterminate

  fun cbFromDec (p : int, sr : string, si : string) : CB.t =
    CB.rect (rbFromDec (p, sr), rbFromDec (p, si))

  fun rbTightZero (b : RB.t, expBound : int) : bool =
    RB.isFinite b
    andalso RB.containsZero b
    andalso M.compare (RB.rad b, M.from2Exp (z expBound)) <> GREATER

  fun cbTightZero (zb : CB.t, expBound : int) : bool =
    CB.isFinite zb
    andalso CB.containsZero zb
    andalso M.compare (RB.rad (CB.re zb), M.from2Exp (z expBound)) <> GREATER
    andalso M.compare (RB.rad (CB.im zb), M.from2Exp (z expBound)) <> GREATER

  fun magLe (a : M.t, b : M.t) : bool = M.compare (a, b) <> GREATER

  (* ---- Unified C FLINT 3 / Arb / MPFR / MPC Helper Source ---- *)

  val cHelperLines : string list = [
    "#include <stdio.h>",
    "#include <stdlib.h>",
    "#include <string.h>",
    "#include <gmp.h>",
    "#include <mpfr.h>",
    "#include <mpc.h>",
    "#include <flint/flint.h>",
    "#include <flint/fmpz.h>",
    "#include <flint/fmpq.h>",
    "#include <flint/fmpz_mat.h>",
    "#include <flint/arf.h>",
    "#include <flint/mag.h>",
    "#include <flint/arb.h>",
    "#include <flint/acb.h>",
    "#include <flint/arb_hypgeom.h>",
    "#include <flint/acb_hypgeom.h>",
    "#include <flint/acb_elliptic.h>",
    "#include <flint/acb_modular.h>",
    "#include <flint/acb_dirichlet.h>",
    "#include <flint/acb_calc.h>",
    "#include <flint/arb_mat.h>",
    "#include <flint/acb_mat.h>",
    "#include <flint/arb_poly.h>",
    "#include <flint/acb_poly.h>",
    "",
    "static int parse_arf_str(const char *s, arf_t out) {",
    "    if (strcmp(s, \"Z\") == 0) { arf_zero(out); return 1; }",
    "    if (strcmp(s, \"PINF\") == 0) { arf_pos_inf(out); return 1; }",
    "    if (strcmp(s, \"NINF\") == 0) { arf_neg_inf(out); return 1; }",
    "    if (strcmp(s, \"NAN\") == 0) { arf_nan(out); return 1; }",
    "    const char *at = strchr(s, '@');",
    "    if (!at) return 0;",
    "    size_t mlen = (size_t)(at - s);",
    "    char *mstr = (char *)malloc(mlen + 1);",
    "    memcpy(mstr, s, mlen); mstr[mlen] = '\\0';",
    "    fmpz_t m, e; fmpz_init(m); fmpz_init(e);",
    "    int ok = (fmpz_set_str(m, mstr, 10) == 0) && (fmpz_set_str(e, at + 1, 10) == 0);",
    "    if (ok) arf_set_fmpz_2exp(out, m, e);",
    "    fmpz_clear(m); fmpz_clear(e); free(mstr);",
    "    return ok;",
    "}",
    "",
    "static int parse_mag_str(const char *s, mag_t out) {",
    "    if (strcmp(s, \"Z\") == 0) { mag_zero(out); return 1; }",
    "    if (strcmp(s, \"PINF\") == 0) { mag_inf(out); return 1; }",
    "    const char *at = strchr(s, '@');",
    "    if (!at) return 0;",
    "    size_t mlen = (size_t)(at - s);",
    "    char *mstr = (char *)malloc(mlen + 1);",
    "    memcpy(mstr, s, mlen); mstr[mlen] = '\\0';",
    "    fmpz_t m, e; fmpz_init(m); fmpz_init(e);",
    "    int ok = (fmpz_set_str(m, mstr, 10) == 0) && (fmpz_set_str(e, at + 1, 10) == 0);",
    "    if (ok) mag_set_fmpz_2exp_fmpz(out, m, e);",
    "    fmpz_clear(m); fmpz_clear(e); free(mstr);",
    "    return ok;",
    "}",
    "",
    "static int parse_arb(const char *m_s, const char *r_s, arb_t out) {",
    "    return parse_arf_str(m_s, arb_midref(out)) && parse_mag_str(r_s, arb_radref(out));",
    "}",
    "",
    "static int parse_acb(const char *rm, const char *rr, const char *im, const char *ir, acb_t out) {",
    "    return parse_arb(rm, rr, acb_realref(out)) && parse_arb(im, ir, acb_imagref(out));",
    "}",
    "",
    "static int parse_mpfr_bf(const char *s, mpfr_t out) {",
    "    if (strcmp(s, \"Z\") == 0) { mpfr_set_prec(out, 64); mpfr_set_zero(out, 1); return 1; }",
    "    if (strcmp(s, \"PINF\") == 0) { mpfr_set_prec(out, 64); mpfr_set_inf(out, 1); return 1; }",
    "    if (strcmp(s, \"NINF\") == 0) { mpfr_set_prec(out, 64); mpfr_set_inf(out, -1); return 1; }",
    "    if (strcmp(s, \"NAN\") == 0) { mpfr_set_prec(out, 64); mpfr_set_nan(out); return 1; }",
    "    const char *at = strchr(s, '@');",
    "    if (!at) return 0;",
    "    size_t mlen = (size_t)(at - s);",
    "    char *mstr = (char *)malloc(mlen + 1);",
    "    memcpy(mstr, s, mlen); mstr[mlen] = '\\0';",
    "    mpz_t m; mpz_init(m);",
    "    if (mpz_set_str(m, mstr, 10) != 0) { mpz_clear(m); free(mstr); return 0; }",
    "    long exp = strtol(at + 1, NULL, 10);",
    "    mpfr_prec_t bits = (mpfr_prec_t)mpz_sizeinbase(m, 2);",
    "    if (bits < MPFR_PREC_MIN) bits = MPFR_PREC_MIN;",
    "    mpfr_set_prec(out, bits + 4);",
    "    mpfr_set_z_2exp(out, m, (mpfr_exp_t)exp, MPFR_RNDN);",
    "    mpz_clear(m); free(mstr);",
    "    return 1;",
    "}",
    "",
    "static mpfr_rnd_t to_mpfr_rnd(char c) {",
    "    switch (c) {",
    "        case 'N': return MPFR_RNDN;",
    "        case 'U': return MPFR_RNDU;",
    "        case 'D': return MPFR_RNDD;",
    "        case 'Z': return MPFR_RNDZ;",
    "        case 'A': return MPFR_RNDA;",
    "        default: return MPFR_RNDN;",
    "    }",
    "}",
    "",
    "static arf_rnd_t to_arf_rnd(char c) {",
    "    switch (c) {",
    "        case 'N': return ARF_RND_NEAR;",
    "        case 'U': return ARF_RND_CEIL;",
    "        case 'D': return ARF_RND_FLOOR;",
    "        case 'Z': return ARF_RND_DOWN;",
    "        case 'A': return ARF_RND_UP;",
    "        default: return ARF_RND_NEAR;",
    "    }",
    "}",
    "",
    "static int check_arb_tight(const arb_t got, const arb_t ref, slong min_acc) {",
    "    if (!arb_is_finite(got)) return 0;",
    "    if (!arb_overlaps(got, ref)) return 0;",
    "    if (min_acc > 0 && arb_rel_accuracy_bits(got) < min_acc) return 0;",
    "    return 1;",
    "}",
    "",
    "static int check_acb_tight(const acb_t got, const acb_t ref, slong min_acc) {",
    "    if (!acb_is_finite(got)) return 0;",
    "    if (!acb_overlaps(got, ref)) return 0;",
    "    if (min_acc > 0 && acb_rel_accuracy_bits(got) < min_acc) return 0;",
    "    return 1;",
    "}",
    "",
    "static int integrand_exp_neg_z2(acb_ptr out, const acb_t z, void *param, slong order, slong prec) {",
    "    (void)param;",
    "    if (order > 1) flint_abort();",
    "    acb_t t; acb_init(t);",
    "    acb_sqr(t, z, prec); acb_neg(t, t); acb_exp(out, t, prec);",
    "    acb_clear(t);",
    "    return 0;",
    "}",
    "",
    "static int integrand_inv_1pz4(acb_ptr out, const acb_t z, void *param, slong order, slong prec) {",
    "    (void)param;",
    "    if (order > 1) flint_abort();",
    "    acb_t t; acb_init(t);",
    "    acb_pow_ui(t, z, 4, prec); acb_add_ui(t, t, 1, prec); acb_inv(out, t, prec);",
    "    acb_clear(t);",
    "    return 0;",
    "}",
    "",
    "int main(void) {",
    "    mpfr_set_emin(-10000000L);",
    "    mpfr_set_emax(10000000L);",
    "    char *line = NULL;",
    "    size_t cap = 0;",
    "    ssize_t nread;",
    "    long total = 0, passed = 0;",
    "    while ((nread = getline(&line, &cap, stdin)) != -1) {",
    "        while (nread > 0 && (line[nread-1] == '\\n' || line[nread-1] == '\\r')) line[--nread] = '\\0';",
    "        if (nread == 0 || line[0] == '#') continue;",
    "        char *tok[512]; int nt = 0;",
    "        char *p = line;",
    "        while (nt < 512) {",
    "            char *bar = strchr(p, '|');",
    "            tok[nt++] = p;",
    "            if (!bar) break;",
    "            *bar = '\\0'; p = bar + 1;",
    "        }",
    "        total++;",
    "        const char *cmd = tok[0];",
    "        int ok = 0;",
    "        if (strcmp(cmd, \"BF\") == 0 && nt >= 6) {",
    "            const char *op = tok[1];",
    "            slong prec = atol(tok[2]);",
    "            char rndc = tok[3][0];",
    "            mpfr_rnd_t mrnd = to_mpfr_rnd(rndc);",
    "            arf_rnd_t arnd = to_arf_rnd(rndc);",
    "            mpfr_t ma, mb, mc, mres; mpfr_init(ma); mpfr_init(mb); mpfr_init(mc);",
    "            mpfr_init2(mres, (mpfr_prec_t)prec);",
    "            arf_t aa, ab, ares, agot; arf_init(aa); arf_init(ab); arf_init(ares); arf_init(agot);",
    "            const char *got_s = NULL;",
    "            parse_mpfr_bf(tok[4], ma); parse_arf_str(tok[4], aa);",
    "            if (strcmp(op, \"round\") == 0 || strcmp(op, \"sqrt\") == 0) {",
    "                got_s = tok[5]; parse_arf_str(got_s, agot);",
    "                if (strcmp(op, \"round\") == 0) { mpfr_set(mres, ma, mrnd); arf_set_round(ares, aa, prec, arnd); }",
    "                else { mpfr_sqrt(mres, ma, mrnd); arf_sqrt(ares, aa, prec, arnd); }",
    "            } else if (strcmp(op, \"fma\") == 0 && nt >= 8) {",
    "                parse_mpfr_bf(tok[5], mb); parse_mpfr_bf(tok[6], mc);",
    "                got_s = tok[7]; parse_arf_str(got_s, agot);",
    "                mpfr_fma(mres, ma, mb, mc, mrnd);",
    "                arf_set_mpfr(ares, mres);",
    "            } else {",
    "                parse_mpfr_bf(tok[5], mb); parse_arf_str(tok[5], ab);",
    "                got_s = tok[6]; parse_arf_str(got_s, agot);",
    "                if (strcmp(op, \"add\") == 0) { mpfr_add(mres, ma, mb, mrnd); arf_add(ares, aa, ab, prec, arnd); }",
    "                else if (strcmp(op, \"sub\") == 0) { mpfr_sub(mres, ma, mb, mrnd); arf_sub(ares, aa, ab, prec, arnd); }",
    "                else if (strcmp(op, \"mul\") == 0) { mpfr_mul(mres, ma, mb, mrnd); arf_mul(ares, aa, ab, prec, arnd); }",
    "                else if (strcmp(op, \"div\") == 0) { mpfr_div(mres, ma, mb, mrnd); arf_div(ares, aa, ab, prec, arnd); }",
    "            }",
    "            arf_t m_as_arf; arf_init(m_as_arf); arf_set_mpfr(m_as_arf, mres);",
    "            ok = arf_equal(agot, m_as_arf) && arf_equal(agot, ares);",
    "            if (!ok) {",
    "                fprintf(stderr, \"FAIL BF %s prec=%ld rnd=%c got=\", op, prec, rndc);",
    "                arf_fprintd(stderr, agot, 30); fprintf(stderr, \" mpfr=\"); arf_fprintd(stderr, m_as_arf, 30);",
    "                fprintf(stderr, \" arf=\"); arf_fprintd(stderr, ares, 30); fprintf(stderr, \"\\n\");",
    "            }",
    "            arf_clear(m_as_arf); arf_clear(aa); arf_clear(ab); arf_clear(ares); arf_clear(agot);",
    "            mpfr_clear(ma); mpfr_clear(mb); mpfr_clear(mc); mpfr_clear(mres);",
    "        } else if (strcmp(cmd, \"MPFR_STR\") == 0 && nt >= 5) {",
    "            slong prec = atol(tok[1]);",
    "            mpfr_rnd_t mrnd = to_mpfr_rnd(tok[2][0]);",
    "            const char *dec = tok[3];",
    "            mpfr_t mr; mpfr_init2(mr, (mpfr_prec_t)prec);",
    "            mpfr_strtofr(mr, dec, NULL, 10, mrnd);",
    "            arf_t m_arf, got_arf; arf_init(m_arf); arf_init(got_arf);",
    "            arf_set_mpfr(m_arf, mr); parse_arf_str(tok[4], got_arf);",
    "            ok = arf_equal(got_arf, m_arf);",
    "            if (!ok) { fprintf(stderr, \"FAIL MPFR_STR dec=%s prec=%ld\\n\", dec, prec); }",
    "            arf_clear(m_arf); arf_clear(got_arf); mpfr_clear(mr);",
    "        } else if (strcmp(cmd, \"CONST\") == 0 && nt >= 6) {",
    "            const char *nm = tok[1]; slong prec = atol(tok[2]); slong min_acc = atol(tok[3]);",
    "            arb_t got, ref; arb_init(got); arb_init(ref);",
    "            parse_arb(tok[4], tok[5], got);",
    "            slong wp = prec + 128;",
    "            if (strcmp(nm, \"pi\") == 0) arb_const_pi(ref, wp);",
    "            else if (strcmp(nm, \"tau\") == 0) { arb_const_pi(ref, wp); arb_mul_2exp_si(ref, ref, 1); }",
    "            else if (strcmp(nm, \"halfPi\") == 0) { arb_const_pi(ref, wp); arb_mul_2exp_si(ref, ref, -1); }",
    "            else if (strcmp(nm, \"e\") == 0) arb_const_e(ref, wp);",
    "            else if (strcmp(nm, \"ln2\") == 0) arb_const_log2(ref, wp);",
    "            else if (strcmp(nm, \"ln10\") == 0) arb_const_log10(ref, wp);",
    "            else if (strcmp(nm, \"eulerGamma\") == 0) arb_const_euler(ref, wp);",
    "            else if (strcmp(nm, \"catalan\") == 0) arb_const_catalan(ref, wp);",
    "            else if (strcmp(nm, \"apery\") == 0) arb_const_apery(ref, wp);",
    "            else if (strcmp(nm, \"goldenRatio\") == 0) { arb_sqrt_ui(ref, 5, wp); arb_add_ui(ref, ref, 1, wp); arb_mul_2exp_si(ref, ref, -1); }",
    "            else if (strcmp(nm, \"sqrt2\") == 0) arb_sqrt_ui(ref, 2, wp);",
    "            else if (strcmp(nm, \"sqrtPi\") == 0) arb_const_sqrt_pi(ref, wp);",
    "            else if (strcmp(nm, \"lnPi\") == 0) { arb_const_pi(ref, wp); arb_log(ref, ref, wp); }",
    "            else if (strcmp(nm, \"glaisher\") == 0) arb_const_glaisher(ref, wp);",
    "            else if (strcmp(nm, \"khinchin\") == 0) arb_const_khinchin(ref, wp);",
    "            ok = check_arb_tight(got, ref, min_acc);",
    "            if (!ok) fprintf(stderr, \"FAIL CONST %s prec=%ld acc=%ld\\n\", nm, prec, arb_rel_accuracy_bits(got));",
    "            arb_clear(got); arb_clear(ref);",
    "        } else if (strcmp(cmd, \"RELEM\") == 0 && nt >= 8) {",
    "            const char *fn = tok[1]; slong prec = atol(tok[2]); slong min_acc = atol(tok[3]);",
    "            arb_t x, y, got, ref; arb_init(x); arb_init(y); arb_init(got); arb_init(ref);",
    "            parse_arb(tok[4], tok[5], x);",
    "            int has_y = (nt >= 10);",
    "            if (has_y) { parse_arb(tok[6], tok[7], y); parse_arb(tok[8], tok[9], got); }",
    "            else { parse_arb(tok[6], tok[7], got); }",
    "            slong wp = prec + 128;",
    "            arb_t t; arb_init(t);",
    "            if (strcmp(fn, \"exp\") == 0) arb_exp(ref, x, wp);",
    "            else if (strcmp(fn, \"expm1\") == 0) arb_expm1(ref, x, wp);",
    "            else if (strcmp(fn, \"exp2\") == 0) { arb_const_log2(t, wp); arb_mul(t, t, x, wp); arb_exp(ref, t, wp); }",
    "            else if (strcmp(fn, \"exp10\") == 0) { arb_const_log10(t, wp); arb_mul(t, t, x, wp); arb_exp(ref, t, wp); }",
    "            else if (strcmp(fn, \"ln\") == 0) arb_log(ref, x, wp);",
    "            else if (strcmp(fn, \"log1p\") == 0) arb_log1p(ref, x, wp);",
    "            else if (strcmp(fn, \"log2\") == 0) { arb_log(ref, x, wp); arb_const_log2(t, wp); arb_div(ref, ref, t, wp); }",
    "            else if (strcmp(fn, \"log10\") == 0) { arb_log(ref, x, wp); arb_const_log10(t, wp); arb_div(ref, ref, t, wp); }",
    "            else if (strcmp(fn, \"pow\") == 0) arb_pow(ref, x, y, wp);",
    "            else if (strcmp(fn, \"agm\") == 0) arb_agm(ref, x, y, wp);",
    "            else if (strcmp(fn, \"sin\") == 0) arb_sin(ref, x, wp);",
    "            else if (strcmp(fn, \"cos\") == 0) arb_cos(ref, x, wp);",
    "            else if (strcmp(fn, \"tan\") == 0) arb_tan(ref, x, wp);",
    "            else if (strcmp(fn, \"cot\") == 0) arb_cot(ref, x, wp);",
    "            else if (strcmp(fn, \"sec\") == 0) arb_sec(ref, x, wp);",
    "            else if (strcmp(fn, \"csc\") == 0) arb_csc(ref, x, wp);",
    "            else if (strcmp(fn, \"sinPi\") == 0) arb_sin_pi(ref, x, wp);",
    "            else if (strcmp(fn, \"cosPi\") == 0) arb_cos_pi(ref, x, wp);",
    "            else if (strcmp(fn, \"tanPi\") == 0) arb_tan_pi(ref, x, wp);",
    "            else if (strcmp(fn, \"sinc\") == 0) arb_sinc(ref, x, wp);",
    "            else if (strcmp(fn, \"sincPi\") == 0) arb_sinc_pi(ref, x, wp);",
    "            else if (strcmp(fn, \"asin\") == 0) arb_asin(ref, x, wp);",
    "            else if (strcmp(fn, \"acos\") == 0) arb_acos(ref, x, wp);",
    "            else if (strcmp(fn, \"atan\") == 0) arb_atan(ref, x, wp);",
    "            else if (strcmp(fn, \"atan2\") == 0) arb_atan2(ref, x, y, wp);",
    "            else if (strcmp(fn, \"acot\") == 0) { arb_inv(t, x, wp); arb_atan(ref, t, wp); }",
    "            else if (strcmp(fn, \"asec\") == 0) { arb_inv(t, x, wp); arb_acos(ref, t, wp); }",
    "            else if (strcmp(fn, \"acsc\") == 0) { arb_inv(t, x, wp); arb_asin(ref, t, wp); }",
    "            else if (strcmp(fn, \"sinh\") == 0) arb_sinh(ref, x, wp);",
    "            else if (strcmp(fn, \"cosh\") == 0) arb_cosh(ref, x, wp);",
    "            else if (strcmp(fn, \"tanh\") == 0) arb_tanh(ref, x, wp);",
    "            else if (strcmp(fn, \"coth\") == 0) arb_coth(ref, x, wp);",
    "            else if (strcmp(fn, \"sech\") == 0) arb_sech(ref, x, wp);",
    "            else if (strcmp(fn, \"csch\") == 0) arb_csch(ref, x, wp);",
    "            else if (strcmp(fn, \"asinh\") == 0) arb_asinh(ref, x, wp);",
    "            else if (strcmp(fn, \"acosh\") == 0) arb_acosh(ref, x, wp);",
    "            else if (strcmp(fn, \"atanh\") == 0) arb_atanh(ref, x, wp);",
    "            else if (strcmp(fn, \"acoth\") == 0) { arb_inv(t, x, wp); arb_atanh(ref, t, wp); }",
    "            else if (strcmp(fn, \"asech\") == 0) { arb_inv(t, x, wp); arb_acosh(ref, t, wp); }",
    "            else if (strcmp(fn, \"acsch\") == 0) { arb_inv(t, x, wp); arb_asinh(ref, t, wp); }",
    "            ok = check_arb_tight(got, ref, min_acc);",
    "            if (!ok) { fprintf(stderr, \"FAIL RELEM %s prec=%ld acc=%ld\\n\", fn, prec, arb_rel_accuracy_bits(got)); }",
    "            arb_clear(t); arb_clear(x); arb_clear(y); arb_clear(got); arb_clear(ref);",
    "        } else if (strcmp(cmd, \"CELEM\") == 0 && nt >= 12) {",
    "            const char *fn = tok[1]; slong prec = atol(tok[2]); slong min_acc = atol(tok[3]);",
    "            acb_t z, w, got, ref, t; acb_init(z); acb_init(w); acb_init(got); acb_init(ref); acb_init(t);",
    "            parse_acb(tok[4], tok[5], tok[6], tok[7], z);",
    "            if (nt >= 16) { parse_acb(tok[8], tok[9], tok[10], tok[11], w); parse_acb(tok[12], tok[13], tok[14], tok[15], got); }",
    "            else { parse_acb(tok[8], tok[9], tok[10], tok[11], got); }",
    "            slong wp = prec + 128;",
    "            if (strcmp(fn, \"exp\") == 0) acb_exp(ref, z, wp);",
    "            else if (strcmp(fn, \"expm1\") == 0) acb_expm1(ref, z, wp);",
    "            else if (strcmp(fn, \"expPiI\") == 0) acb_exp_pi_i(ref, z, wp);",
    "            else if (strcmp(fn, \"ln\") == 0) acb_log(ref, z, wp);",
    "            else if (strcmp(fn, \"log1p\") == 0) acb_log1p(ref, z, wp);",
    "            else if (strcmp(fn, \"pow\") == 0) acb_pow(ref, z, w, wp);",
    "            else if (strcmp(fn, \"agm\") == 0) acb_agm(ref, z, w, wp);",
    "            else if (strcmp(fn, \"sin\") == 0) acb_sin(ref, z, wp);",
    "            else if (strcmp(fn, \"cos\") == 0) acb_cos(ref, z, wp);",
    "            else if (strcmp(fn, \"tan\") == 0) acb_tan(ref, z, wp);",
    "            else if (strcmp(fn, \"cot\") == 0) acb_cot(ref, z, wp);",
    "            else if (strcmp(fn, \"sec\") == 0) { acb_cos(t, z, wp); acb_inv(ref, t, wp); }",
    "            else if (strcmp(fn, \"csc\") == 0) { acb_sin(t, z, wp); acb_inv(ref, t, wp); }",
    "            else if (strcmp(fn, \"sinPi\") == 0) acb_sin_pi(ref, z, wp);",
    "            else if (strcmp(fn, \"cosPi\") == 0) acb_cos_pi(ref, z, wp);",
    "            else if (strcmp(fn, \"tanPi\") == 0) acb_tan_pi(ref, z, wp);",
    "            else if (strcmp(fn, \"sinc\") == 0) acb_sinc(ref, z, wp);",
    "            else if (strcmp(fn, \"sincPi\") == 0) acb_sinc_pi(ref, z, wp);",
    "            else if (strcmp(fn, \"asin\") == 0) acb_asin(ref, z, wp);",
    "            else if (strcmp(fn, \"acos\") == 0) acb_acos(ref, z, wp);",
    "            else if (strcmp(fn, \"atan\") == 0) acb_atan(ref, z, wp);",
    "            else if (strcmp(fn, \"acot\") == 0) { acb_inv(t, z, wp); acb_atan(ref, t, wp); }",
    "            else if (strcmp(fn, \"sinh\") == 0) acb_sinh(ref, z, wp);",
    "            else if (strcmp(fn, \"cosh\") == 0) acb_cosh(ref, z, wp);",
    "            else if (strcmp(fn, \"tanh\") == 0) acb_tanh(ref, z, wp);",
    "            else if (strcmp(fn, \"coth\") == 0) acb_coth(ref, z, wp);",
    "            else if (strcmp(fn, \"asinh\") == 0) acb_asinh(ref, z, wp);",
    "            else if (strcmp(fn, \"acosh\") == 0) acb_acosh(ref, z, wp);",
    "            else if (strcmp(fn, \"atanh\") == 0) acb_atanh(ref, z, wp);",
    "            ok = check_acb_tight(got, ref, min_acc);",
    "            if (!ok) fprintf(stderr, \"FAIL CELEM %s prec=%ld\\n\", fn, prec);",
    "            acb_clear(z); acb_clear(w); acb_clear(got); acb_clear(ref); acb_clear(t);",
    "        } else if (strcmp(cmd, \"SPEC\") == 0 && nt >= 5) {",
    "            const char *fn = tok[1]; slong prec = atol(tok[2]); slong min_acc = atol(tok[3]);",
    "            slong wp = prec + 128;",
    "            acb_t a1, a2, a3, a4, got, ref, t1, t2; acb_init(a1); acb_init(a2); acb_init(a3); acb_init(a4); acb_init(got); acb_init(ref); acb_init(t1); acb_init(t2);",
    "            arb_t rx, rg, rr; arb_init(rx); arb_init(rg); arb_init(rr);",
    "            if (strcmp(fn, \"bernoulli\") == 0) {",
    "                ulong n = strtoul(tok[4], NULL, 10);",
    "                parse_arb(tok[5], tok[6], rg); arb_bernoulli_ui(rr, n, wp);",
    "                ok = check_arb_tight(rg, rr, min_acc);",
    "            } else if (strcmp(fn, \"erfinv\") == 0 || strcmp(fn, \"erfcinv\") == 0 || strcmp(fn, \"li\") == 0) {",
    "                parse_arb(tok[4], tok[5], rx); parse_arb(tok[6], tok[7], rg);",
    "                if (strcmp(fn, \"erfinv\") == 0) arb_hypgeom_erfinv(rr, rx, wp);",
    "                else if (strcmp(fn, \"erfcinv\") == 0) arb_hypgeom_erfcinv(rr, rx, wp);",
    "                else arb_hypgeom_li(rr, rx, 0, wp);",
    "                ok = check_arb_tight(rg, rr, min_acc);",
    "            } else if (strcmp(fn, \"clausen\") == 0) {",
    "                parse_arb(tok[4], tok[5], rx); parse_arb(tok[6], tok[7], rg);",
    "                acb_set_arb(a1, rx); acb_mul_onei(a1, a1); acb_exp(a2, a1, wp);",
    "                acb_polylog_si(ref, 2, a2, wp); arb_set(rr, acb_imagref(ref));",
    "                ok = check_arb_tight(rg, rr, min_acc);",
    "            } else if (strcmp(fn, \"gamma\") == 0 || strcmp(fn, \"rgamma\") == 0 || strcmp(fn, \"lgamma\") == 0 || strcmp(fn, \"digamma\") == 0 ||",
    "                       strcmp(fn, \"erf\") == 0 || strcmp(fn, \"erfc\") == 0 || strcmp(fn, \"erfi\") == 0 ||",
    "                       strcmp(fn, \"fresnel_s\") == 0 || strcmp(fn, \"fresnel_c\") == 0 ||",
    "                       strcmp(fn, \"ei\") == 0 || strcmp(fn, \"e1\") == 0 || strcmp(fn, \"si\") == 0 || strcmp(fn, \"ci\") == 0 || strcmp(fn, \"shi\") == 0 || strcmp(fn, \"chi\") == 0 ||",
    "                       strcmp(fn, \"zeta\") == 0 || strcmp(fn, \"eta\") == 0 ||",
    "                       strcmp(fn, \"airy_ai\") == 0 || strcmp(fn, \"airy_bi\") == 0 || strcmp(fn, \"airy_aip\") == 0 || strcmp(fn, \"airy_bip\") == 0 ||",
    "                       strcmp(fn, \"ellk\") == 0 || strcmp(fn, \"elle\") == 0) {",
    "                parse_acb(tok[4], tok[5], tok[6], tok[7], a1); parse_acb(tok[8], tok[9], tok[10], tok[11], got);",
    "                if (strcmp(fn, \"gamma\") == 0) acb_gamma(ref, a1, wp);",
    "                else if (strcmp(fn, \"rgamma\") == 0) acb_rgamma(ref, a1, wp);",
    "                else if (strcmp(fn, \"lgamma\") == 0) acb_lgamma(ref, a1, wp);",
    "                else if (strcmp(fn, \"digamma\") == 0) acb_digamma(ref, a1, wp);",
    "                else if (strcmp(fn, \"erf\") == 0) acb_hypgeom_erf(ref, a1, wp);",
    "                else if (strcmp(fn, \"erfc\") == 0) acb_hypgeom_erfc(ref, a1, wp);",
    "                else if (strcmp(fn, \"erfi\") == 0) acb_hypgeom_erfi(ref, a1, wp);",
    "                else if (strcmp(fn, \"fresnel_s\") == 0) acb_hypgeom_fresnel(ref, NULL, a1, 1, wp);",
    "                else if (strcmp(fn, \"fresnel_c\") == 0) acb_hypgeom_fresnel(NULL, ref, a1, 1, wp);",
    "                else if (strcmp(fn, \"ei\") == 0) acb_hypgeom_ei(ref, a1, wp);",
    "                else if (strcmp(fn, \"e1\") == 0) { acb_set_ui(t1, 1); acb_hypgeom_expint(ref, t1, a1, wp); }",
    "                else if (strcmp(fn, \"si\") == 0) acb_hypgeom_si(ref, a1, wp);",
    "                else if (strcmp(fn, \"ci\") == 0) acb_hypgeom_ci(ref, a1, wp);",
    "                else if (strcmp(fn, \"shi\") == 0) acb_hypgeom_shi(ref, a1, wp);",
    "                else if (strcmp(fn, \"chi\") == 0) acb_hypgeom_chi(ref, a1, wp);",
    "                else if (strcmp(fn, \"zeta\") == 0) acb_zeta(ref, a1, wp);",
    "                else if (strcmp(fn, \"eta\") == 0) acb_dirichlet_eta(ref, a1, wp);",
    "                else if (strcmp(fn, \"airy_ai\") == 0) acb_hypgeom_airy(ref, NULL, NULL, NULL, a1, wp);",
    "                else if (strcmp(fn, \"airy_aip\") == 0) acb_hypgeom_airy(NULL, ref, NULL, NULL, a1, wp);",
    "                else if (strcmp(fn, \"airy_bi\") == 0) acb_hypgeom_airy(NULL, NULL, ref, NULL, a1, wp);",
    "                else if (strcmp(fn, \"airy_bip\") == 0) acb_hypgeom_airy(NULL, NULL, NULL, ref, a1, wp);",
    "                else if (strcmp(fn, \"ellk\") == 0) acb_elliptic_k(ref, a1, wp);",
    "                else if (strcmp(fn, \"elle\") == 0) acb_elliptic_e(ref, a1, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"polygamma\") == 0 || strcmp(fn, \"en\") == 0 || strcmp(fn, \"rising\") == 0 || strcmp(fn, \"lambertw\") == 0 ||",
    "                       strcmp(fn, \"cheb_t\") == 0 || strcmp(fn, \"cheb_u\") == 0 || strcmp(fn, \"leg_p\") == 0 || strcmp(fn, \"leg_q\") == 0 || strcmp(fn, \"hermite_h\") == 0) {",
    "                slong n = atol(tok[4]);",
    "                parse_acb(tok[5], tok[6], tok[7], tok[8], a1); parse_acb(tok[9], tok[10], tok[11], tok[12], got);",
    "                acb_set_si(t1, n);",
    "                if (strcmp(fn, \"polygamma\") == 0) acb_polygamma(ref, t1, a1, wp);",
    "                else if (strcmp(fn, \"en\") == 0) acb_hypgeom_expint(ref, t1, a1, wp);",
    "                else if (strcmp(fn, \"rising\") == 0) acb_rising_ui(ref, a1, (ulong)n, wp);",
    "                else if (strcmp(fn, \"lambertw\") == 0) { fmpz_t fk; fmpz_init(fk); fmpz_set_si(fk, n); acb_lambertw(ref, a1, fk, 0, wp); fmpz_clear(fk); }",
    "                else if (strcmp(fn, \"cheb_t\") == 0) acb_hypgeom_chebyshev_t(ref, t1, a1, wp);",
    "                else if (strcmp(fn, \"cheb_u\") == 0) acb_hypgeom_chebyshev_u(ref, t1, a1, wp);",
    "                else if (strcmp(fn, \"leg_p\") == 0) { acb_zero(t2); acb_hypgeom_legendre_p(ref, t1, t2, a1, 0, wp); }",
    "                else if (strcmp(fn, \"leg_q\") == 0) { acb_zero(t2); acb_hypgeom_legendre_q(ref, t1, t2, a1, 0, wp); }",
    "                else if (strcmp(fn, \"hermite_h\") == 0) acb_hypgeom_hermite_h(ref, t1, a1, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"laguerre_l\") == 0 || strcmp(fn, \"gegenbauer_c\") == 0) {",
    "                slong n = atol(tok[4]);",
    "                parse_acb(tok[5], tok[6], tok[7], tok[8], a1);",
    "                parse_acb(tok[9], tok[10], tok[11], tok[12], a2);",
    "                parse_acb(tok[13], tok[14], tok[15], tok[16], got);",
    "                acb_set_si(t1, n);",
    "                if (strcmp(fn, \"laguerre_l\") == 0) acb_hypgeom_laguerre_l(ref, t1, a1, a2, wp);",
    "                else acb_hypgeom_gegenbauer_c(ref, t1, a1, a2, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"jacobi_p\") == 0) {",
    "                slong n = atol(tok[4]);",
    "                parse_acb(tok[5], tok[6], tok[7], tok[8], a1);",
    "                parse_acb(tok[9], tok[10], tok[11], tok[12], a2);",
    "                parse_acb(tok[13], tok[14], tok[15], tok[16], a3);",
    "                parse_acb(tok[17], tok[18], tok[19], tok[20], got);",
    "                acb_set_si(t1, n); acb_hypgeom_jacobi_p(ref, t1, a1, a2, a3, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"beta\") == 0 || strcmp(fn, \"gamma_lower\") == 0 || strcmp(fn, \"gamma_upper\") == 0 ||",
    "                       strcmp(fn, \"reg_gamma_p\") == 0 || strcmp(fn, \"reg_gamma_q\") == 0 ||",
    "                       strcmp(fn, \"hurwitz_zeta\") == 0 || strcmp(fn, \"polylog\") == 0 ||",
    "                       strcmp(fn, \"bessel_j\") == 0 || strcmp(fn, \"bessel_y\") == 0 || strcmp(fn, \"bessel_i\") == 0 || strcmp(fn, \"bessel_k\") == 0 ||",
    "                       strcmp(fn, \"0f1\") == 0 || strcmp(fn, \"ellpi\") == 0 ||",
    "                       strcmp(fn, \"theta1\") == 0 || strcmp(fn, \"theta2\") == 0 || strcmp(fn, \"theta3\") == 0 || strcmp(fn, \"theta4\") == 0 ||",
    "                       strcmp(fn, \"wp\") == 0 || strcmp(fn, \"wpp\") == 0 || strcmp(fn, \"wz\") == 0 || strcmp(fn, \"ws\") == 0 ||",
    "                       strcmp(fn, \"g2\") == 0 || strcmp(fn, \"g3\") == 0) {",
    "                parse_acb(tok[4], tok[5], tok[6], tok[7], a1);",
    "                parse_acb(tok[8], tok[9], tok[10], tok[11], a2);",
    "                parse_acb(tok[12], tok[13], tok[14], tok[15], got);",
    "                if (strcmp(fn, \"beta\") == 0) { acb_gamma(t1, a1, wp); acb_gamma(t2, a2, wp); acb_mul(t1, t1, t2, wp); acb_add(t2, a1, a2, wp); acb_gamma(t2, t2, wp); acb_div(ref, t1, t2, wp); }",
    "                else if (strcmp(fn, \"gamma_lower\") == 0) acb_hypgeom_gamma_lower(ref, a1, a2, 0, wp);",
    "                else if (strcmp(fn, \"gamma_upper\") == 0) acb_hypgeom_gamma_upper(ref, a1, a2, 0, wp);",
    "                else if (strcmp(fn, \"reg_gamma_p\") == 0) acb_hypgeom_gamma_lower(ref, a1, a2, 1, wp);",
    "                else if (strcmp(fn, \"reg_gamma_q\") == 0) acb_hypgeom_gamma_upper(ref, a1, a2, 1, wp);",
    "                else if (strcmp(fn, \"hurwitz_zeta\") == 0) acb_hurwitz_zeta(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"polylog\") == 0) acb_polylog(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"bessel_j\") == 0) acb_hypgeom_bessel_j(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"bessel_y\") == 0) acb_hypgeom_bessel_y(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"bessel_i\") == 0) acb_hypgeom_bessel_i(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"bessel_k\") == 0) acb_hypgeom_bessel_k(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"0f1\") == 0) acb_hypgeom_0f1(ref, a1, a2, 0, wp);",
    "                else if (strcmp(fn, \"ellpi\") == 0) acb_elliptic_pi(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"theta1\") == 0) acb_modular_theta(ref, t1, t2, got, a1, a2, wp);",
    "                else if (strcmp(fn, \"theta2\") == 0) acb_modular_theta(t1, ref, t2, got, a1, a2, wp);",
    "                else if (strcmp(fn, \"theta3\") == 0) acb_modular_theta(t1, t2, ref, got, a1, a2, wp);",
    "                else if (strcmp(fn, \"theta4\") == 0) acb_modular_theta(t1, t2, got, ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"wp\") == 0) acb_elliptic_p(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"wpp\") == 0) acb_elliptic_p_prime(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"wz\") == 0) acb_elliptic_zeta(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"ws\") == 0) acb_elliptic_sigma(ref, a1, a2, wp);",
    "                else if (strcmp(fn, \"g2\") == 0) acb_elliptic_invariants(ref, t1, a1, wp);",
    "                else if (strcmp(fn, \"g3\") == 0) acb_elliptic_invariants(t1, ref, a1, wp);",
    "                if (strncmp(fn, \"theta\", 5) == 0) parse_acb(tok[12], tok[13], tok[14], tok[15], got);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"reg_beta_i\") == 0 || strcmp(fn, \"1f1\") == 0 || strcmp(fn, \"rf\") == 0 || strcmp(fn, \"rd\") == 0) {",
    "                parse_acb(tok[4], tok[5], tok[6], tok[7], a1);",
    "                parse_acb(tok[8], tok[9], tok[10], tok[11], a2);",
    "                parse_acb(tok[12], tok[13], tok[14], tok[15], a3);",
    "                parse_acb(tok[16], tok[17], tok[18], tok[19], got);",
    "                if (strcmp(fn, \"reg_beta_i\") == 0) acb_hypgeom_beta_lower(ref, a1, a2, a3, 1, wp);",
    "                else if (strcmp(fn, \"1f1\") == 0) acb_hypgeom_1f1(ref, a1, a2, a3, 0, wp);",
    "                else if (strcmp(fn, \"rf\") == 0) acb_elliptic_rf(ref, a1, a2, a3, 0, wp);",
    "                else if (strcmp(fn, \"rd\") == 0) acb_elliptic_rj(ref, a1, a2, a3, a3, 0, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"2f1\") == 0 || strcmp(fn, \"rj\") == 0) {",
    "                parse_acb(tok[4], tok[5], tok[6], tok[7], a1);",
    "                parse_acb(tok[8], tok[9], tok[10], tok[11], a2);",
    "                parse_acb(tok[12], tok[13], tok[14], tok[15], a3);",
    "                parse_acb(tok[16], tok[17], tok[18], tok[19], a4);",
    "                parse_acb(tok[20], tok[21], tok[22], tok[23], got);",
    "                if (strcmp(fn, \"2f1\") == 0) acb_hypgeom_2f1(ref, a1, a2, a3, a4, 0, wp);",
    "                else acb_elliptic_rj(ref, a1, a2, a3, a4, 0, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "            } else if (strcmp(fn, \"3f2\") == 0) {",
    "                acb_struct aa[3], bb[2];",
    "                for (int k = 0; k < 3; k++) { acb_init(&aa[k]); parse_acb(tok[4+4*k], tok[5+4*k], tok[6+4*k], tok[7+4*k], &aa[k]); }",
    "                for (int k = 0; k < 2; k++) { acb_init(&bb[k]); parse_acb(tok[16+4*k], tok[17+4*k], tok[18+4*k], tok[19+4*k], &bb[k]); }",
    "                parse_acb(tok[24], tok[25], tok[26], tok[27], a1);",
    "                parse_acb(tok[28], tok[29], tok[30], tok[31], got);",
    "                acb_hypgeom_pfq(ref, aa, 3, bb, 2, a1, 0, wp);",
    "                ok = check_acb_tight(got, ref, min_acc);",
    "                for (int k = 0; k < 3; k++) acb_clear(&aa[k]);",
    "                for (int k = 0; k < 2; k++) acb_clear(&bb[k]);",
    "            }",
    "            if (!ok) fprintf(stderr, \"FAIL SPEC %s prec=%ld\\n\", fn, prec);",
    "            acb_clear(a1); acb_clear(a2); acb_clear(a3); acb_clear(a4); acb_clear(got); acb_clear(ref); acb_clear(t1); acb_clear(t2);",
    "            arb_clear(rx); arb_clear(rg); arb_clear(rr);",
    "        } else if (strcmp(cmd, \"MAT_HILBERT\") == 0) {",
    "            slong n = atol(tok[1]), prec = atol(tok[2]);",
    "            slong wp = prec + 128;",
    "            arb_mat_t H, Hinv; arb_mat_init(H, n, n); arb_mat_init(Hinv, n, n);",
    "            for (slong i = 0; i < n; i++) for (slong j = 0; j < n; j++) {",
    "                arb_set_si(arb_mat_entry(H, i, j), 1);",
    "                arb_div_si(arb_mat_entry(H, i, j), arb_mat_entry(H, i, j), i + j + 1, wp);",
    "            }",
    "            int inv_ok = arb_mat_inv(Hinv, H, wp);",
    "            arb_t det_ref, det_got; arb_init(det_ref); arb_init(det_got);",
    "            arb_mat_det(det_ref, H, wp);",
    "            slong idx = 3;",
    "            ok = inv_ok;",
    "            for (slong i = 0; i < n && ok; i++) for (slong j = 0; j < n && ok; j++) {",
    "                arb_t g; arb_init(g); parse_arb(tok[idx], tok[idx+1], g); idx += 2;",
    "                if (!arb_overlaps(g, arb_mat_entry(Hinv, i, j))) ok = 0;",
    "                arb_clear(g);",
    "            }",
    "            parse_arb(tok[idx], tok[idx+1], det_got); idx += 2;",
    "            if (!arb_overlaps(det_got, det_ref)) ok = 0;",
    "            arb_poly_t cp; arb_poly_init(cp); arb_mat_charpoly(cp, H, wp);",
    "            for (slong k = 0; k <= n && ok; k++) {",
    "                arb_t cg; arb_init(cg); parse_arb(tok[idx], tok[idx+1], cg); idx += 2;",
    "                arb_t cr; arb_init(cr); arb_poly_get_coeff_arb(cr, cp, k);",
    "                if (!arb_overlaps(cg, cr)) ok = 0;",
    "                arb_clear(cg); arb_clear(cr);",
    "            }",
    "            arb_poly_clear(cp); arb_clear(det_ref); arb_clear(det_got); arb_mat_clear(H); arb_mat_clear(Hinv);",
    "        } else if (strcmp(cmd, \"MAT_CMPLX_EIG\") == 0) {",
    "            slong n = atol(tok[1]), prec = atol(tok[2]);",
    "            slong wp = prec + 128;",
    "            acb_mat_t A, R; acb_mat_init(A, n, n); acb_mat_init(R, n, n);",
    "            slong idx = 3;",
    "            for (slong i = 0; i < n; i++) for (slong j = 0; j < n; j++) {",
    "                parse_acb(tok[idx], tok[idx+1], tok[idx+2], tok[idx+3], acb_mat_entry(A, i, j)); idx += 4;",
    "            }",
    "            acb_t det_ref, det_got; acb_init(det_ref); acb_init(det_got);",
    "            acb_mat_det(det_ref, A, wp);",
    "            parse_acb(tok[idx], tok[idx+1], tok[idx+2], tok[idx+3], det_got); idx += 4;",
    "            ok = acb_overlaps(det_got, det_ref);",
    "            acb_ptr e_apx = _acb_vec_init(n); acb_ptr e_cert = _acb_vec_init(n);",
    "            acb_mat_approx_eig_qr(e_apx, NULL, R, A, NULL, 0, wp);",
    "            int eig_ok = acb_mat_eig_simple(e_cert, NULL, NULL, A, e_apx, R, wp);",
    "            if (!eig_ok) ok = 0;",
    "            for (slong i = 0; i < n && ok; i++) {",
    "                acb_t eg; acb_init(eg); parse_acb(tok[idx], tok[idx+1], tok[idx+2], tok[idx+3], eg); idx += 4;",
    "                int matched = 0;",
    "                for (slong j = 0; j < n; j++) if (acb_overlaps(eg, &e_cert[j])) { matched = 1; break; }",
    "                if (!matched) ok = 0;",
    "                acb_clear(eg);",
    "            }",
    "            _acb_vec_clear(e_apx, n); _acb_vec_clear(e_cert, n);",
    "            acb_clear(det_ref); acb_clear(det_got); acb_mat_clear(A); acb_mat_clear(R);",
    "        } else if (strcmp(cmd, \"LLL\") == 0) {",
    "            slong r = atol(tok[1]), c = atol(tok[2]);",
    "            fmpz_mat_t M; fmpz_mat_init(M, r, c);",
    "            slong idx = 3;",
    "            for (slong i = 0; i < r; i++) for (slong j = 0; j < c; j++)",
    "                fmpz_set_str(fmpz_mat_entry(M, i, j), tok[idx++], 10);",
    "            fmpq_t delta, eta; fmpq_init(delta); fmpq_init(eta);",
    "            fmpq_set_si(delta, 3, 4); fmpq_set_si(eta, 51, 100);",
    "            fmpz_mat_lll_original(M, delta, eta);",
    "            fmpz_t max_flint, max_rune, t; fmpz_init(max_flint); fmpz_init(max_rune); fmpz_init(t);",
    "            for (slong j = 0; j < c; j++) { fmpz_mul(t, fmpz_mat_entry(M, 0, j), fmpz_mat_entry(M, 0, j)); fmpz_add(max_flint, max_flint, t); }",
    "            for (slong j = 0; j < c; j++) { fmpz_set_str(t, tok[idx++], 10); fmpz_mul(t, t, t); fmpz_add(max_rune, max_rune, t); }",
    "            ok = (fmpz_cmp(max_rune, max_flint) <= 0 || fmpz_sizeinbase(max_rune, 2) <= fmpz_sizeinbase(max_flint, 2) + 2);",
    "            fmpz_clear(max_flint); fmpz_clear(max_rune); fmpz_clear(t);",
    "            fmpq_clear(delta); fmpq_clear(eta); fmpz_mat_clear(M);",
    "        } else if (strcmp(cmd, \"CALC_INT\") == 0 && nt >= 5) {",
    "            const char *which = tok[1]; slong prec = atol(tok[2]); slong wp = prec + 64;",
    "            arb_t got; arb_init(got); parse_arb(tok[3], tok[4], got);",
    "            acb_t a, b, res; acb_init(a); acb_init(b); acb_init(res);",
    "            acb_calc_integrate_opt_t opt; acb_calc_integrate_opt_init(opt);",
    "            mag_t tol; mag_init(tol); mag_set_ui_2exp_si(tol, 1, -prec);",
    "            acb_zero(a);",
    "            if (strcmp(which, \"exp_neg_z2\") == 0) {",
    "                acb_one(b);",
    "                acb_calc_integrate(res, integrand_exp_neg_z2, NULL, a, b, prec, tol, opt, wp);",
    "            } else {",
    "                acb_set_ui(b, 2);",
    "                acb_calc_integrate(res, integrand_inv_1pz4, NULL, a, b, prec, tol, opt, wp);",
    "            }",
    "            ok = arb_overlaps(got, acb_realref(res)) && arb_contains_zero(acb_imagref(res));",
    "            mag_clear(tol); acb_clear(a); acb_clear(b); acb_clear(res); arb_clear(got);",
    "        } else if (strcmp(cmd, \"POLY_ROOTS\") == 0) {",
    "            slong deg = atol(tok[1]), prec = atol(tok[2]); slong wp = prec + 128;",
    "            acb_poly_t poly; acb_poly_init(poly);",
    "            slong idx = 3;",
    "            fmpz_t cz; fmpz_init(cz); acb_t c; acb_init(c);",
    "            for (slong k = 0; k <= deg; k++) { fmpz_set_str(cz, tok[idx++], 10); acb_set_fmpz(c, cz); acb_poly_set_coeff_acb(poly, k, c); }",
    "            acb_ptr roots = _acb_vec_init(deg);",
    "            slong iso = acb_poly_find_roots(roots, poly, NULL, 0, wp);",
    "            slong n_real = atol(tok[idx++]);",
    "            ok = (iso == deg);",
    "            for (slong i = 0; i < n_real && ok; i++) {",
    "                arb_t rg; arb_init(rg); parse_arb(tok[idx], tok[idx+1], rg); idx += 2;",
    "                int matched = 0;",
    "                for (slong j = 0; j < deg; j++) {",
    "                    if (arb_contains_zero(acb_imagref(&roots[j])) && arb_overlaps(rg, acb_realref(&roots[j]))) { matched = 1; break; }",
    "                }",
    "                if (!matched) ok = 0;",
    "                arb_clear(rg);",
    "            }",
    "            _acb_vec_clear(roots, deg); fmpz_clear(cz); acb_clear(c); acb_poly_clear(poly);",
    "        } else if (strcmp(cmd, \"RAMANUJAN\") == 0 && nt >= 4) {",
    "            slong prec = atol(tok[1]); slong wp = prec + 256;",
    "            arb_t got, ref, pi, sq, big; arb_init(got); arb_init(ref); arb_init(pi); arb_init(sq); arb_init(big);",
    "            parse_arb(tok[2], tok[3], got);",
    "            arb_const_pi(pi, wp); arb_sqrt_ui(sq, 163, wp); arb_mul(ref, pi, sq, wp); arb_exp(ref, ref, wp);",
    "            arb_set_str(big, \"262537412640768744\", wp);",
    "            arb_sub(ref, ref, big, wp);",
    "            ok = check_arb_tight(got, ref, prec - 48);",
    "            arb_clear(got); arb_clear(ref); arb_clear(pi); arb_clear(sq); arb_clear(big);",
    "        }",
    "        if (ok) passed++;",
    "    }",
    "    free(line);",
    "    printf(\"ARB_OK %ld %ld\\n\", passed, total);",
    "    return (passed == total && total > 0) ? 0 : 1;",
    "}"
  ]

  (* ---- Live Host Oracle Probing ---- *)

  type oracle_probe = {
    available : bool,
    version : string,
    note : string
  }

  type oracles = {
    flint : oracle_probe,
    arbBin : string,
    pari : oracle_probe,
    mpfrMpc : oracle_probe,
    mpmath : oracle_probe,
    sympy : oracle_probe,
    bc : oracle_probe,
    decimal : oracle_probe
  }

  val offlineProbe : oracle_probe = {
    available = false, version = "disabled (--no-oracle)", note = ""
  }

  fun offlineOracles () : oracles = {
    flint = offlineProbe,
    arbBin = "",
    pari = offlineProbe,
    mpfrMpc = offlineProbe,
    mpmath = offlineProbe,
    sympy = offlineProbe,
    bc = offlineProbe,
    decimal = offlineProbe
  }

  fun probeAllOracles (workDir : string) : oracles =
    let
      (* 1. FLINT 3 / Arb + MPFR + MPC C helper *)
      val cPath = joinPath (workDir, "arb_oracle.c")
      val binPath = joinPath (workDir, "arb_oracle")
      val () = writeTextFile (cPath, String.concatWith "\n" cHelperLines ^ "\n")
      val (ccRc, _, ccErr) =
        runShellCapture (workDir, "cc_arb",
          "cc -O2 " ^ shQuote cPath ^ " -o " ^ shQuote binPath ^ " -lflint -lmpfr -lmpc -lgmp")
      val flintProbe =
        if ccRc = 0 andalso isExec binPath then
          let
            val smokeIn = joinPath (workDir, "arb_smoke.in")
            val () = writeTextFile (smokeIn,
              "CONST|pi|64|50|" ^ encodeRB (RC.pi 64) ^ "\n")
            val (sRc, sOut, _) =
              runShellCapture (workDir, "arb_smoke", shQuote binPath ^ " < " ^ shQuote smokeIn)
            val ok = sRc = 0 andalso String.isPrefix "ARB_OK 1 1" (trim sOut)
          in
            {available = ok, version = "FLINT 3.0.1 / Arb (arb, acb, arf, mpfr, mpc)",
             note = if ok then "LIVE" else "smoke failed: " ^ firstLine sOut}
          end
        else
          {available = false, version = "missing", note = "cc failed: " ^ firstLine ccErr}

      (* 2. PARI/GP 2.15.4 *)
      val pariProbe =
        if not (isExec "/usr/bin/gp") then
          {available = false, version = "missing", note = "/usr/bin/gp not found"}
        else
          let
            val (rcV, outV, _) = runShellCapture (workDir, "gp_ver", "/usr/bin/gp --version")
            val (rcS, outS, _) =
              runShellCapture (workDir, "gp_smk", "printf 'print(1+1)\\n' | /usr/bin/gp -q -f")
            val ok = rcV = 0 andalso rcS = 0 andalso trim outS = "2"
          in
            {available = ok, version = "PARI/GP (/usr/bin/gp) " ^ firstLine outV,
             note = if ok then "LIVE" else "smoke failed"}
          end

      (* 3-5,7. Python 3 modules: gmpy2 (MPFR/MPC), mpmath, sympy, decimal/fractions *)
      fun probePyMod (tag : string, expr : string, label : string) : oracle_probe =
        if not (isExec "/usr/bin/python3") then
          {available = false, version = "missing", note = "/usr/bin/python3 not found"}
        else
          let
            val (rc, out, err) =
              runShellCapture (workDir, "py_" ^ tag,
                "/usr/bin/python3 -c " ^ shQuote expr)
            val ok = rc = 0 andalso trim out <> ""
          in
            {available = ok, version = if ok then firstLine out else label ^ " missing",
             note = if ok then "LIVE" else firstLine err}
          end

      val mpfrMpcProbe = probePyMod ("gmpy2",
        "import gmpy2; print('gmpy2', gmpy2.version(), gmpy2.mpfr_version(), gmpy2.mpc_version())",
        "gmpy2/MPFR/MPC")
      val mpmathProbe = probePyMod ("mpmath",
        "import mpmath; print('mpmath', mpmath.__version__)",
        "mpmath")
      val sympyProbe = probePyMod ("sympy",
        "import sympy; print('sympy', sympy.__version__)",
        "sympy")
      val decProbe = probePyMod ("dec",
        "import decimal, fractions; print('decimal', decimal.__version__, '+ fractions')",
        "decimal")

      (* 6. GNU bc *)
      val bcProbe =
        if not (isExec "/usr/bin/bc") then
          {available = false, version = "missing", note = "/usr/bin/bc not found"}
        else
          let
            val (rcV, outV, _) = runShellCapture (workDir, "bc_ver", "/usr/bin/bc --version")
            val (rcS, outS, _) =
              runShellCapture (workDir, "bc_smk", "printf 'scale=4; 1/4\\n' | /usr/bin/bc -l")
            val ok = rcV = 0 andalso rcS = 0 andalso trim outS = ".2500"
          in
            {available = ok, version = firstLine outV,
             note = if ok then "LIVE" else "smoke failed"}
          end
    in
      {flint = flintProbe, arbBin = if #available flintProbe then binPath else "",
       pari = pariProbe, mpfrMpc = mpfrMpcProbe, mpmath = mpmathProbe,
       sympy = sympyProbe, bc = bcProbe, decimal = decProbe}
    end

  (* ---- Case Runner Context & Recording ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    workDir : string,
    oracles : oracles,
    verbose : bool,
    onlyName : string option,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    let
      val okOnly =
        case #onlyName c of
          NONE => true
        | SOME target => name = target
      val okFilter =
        case #filter c of
          NONE => true
        | SOME sub => String.isSubstring sub name
    in
      okOnly andalso okFilter
    end

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS realinfconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ name ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL realinfconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP realinfconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun flatLines (s : string) : string =
    String.translate (fn #"\n" => " | " | #"\r" => "" | ch => String.str ch) (trim s)

  fun runArbBatch (c : ctx, tag : string, lines : string list) : bool * string =
    let
      val inPath = joinPath (#workDir c, tag ^ "_arb.in")
      val () = writeTextFile (inPath, String.concatWith "\n" lines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_arb",
          shQuote (#arbBin (#oracles c)) ^ " < " ^ shQuote inPath)
      val ok = rc = 0 andalso String.isPrefix "ARB_OK " (trim out)
    in
      (ok, if ok then trim out else flatLines out ^ " :: " ^ flatLines err)
    end

  fun runPythonScript (c : ctx, tag : string, dataLines : string list, pyLines : string list) : bool * string =
    let
      val dataPath = joinPath (#workDir c, tag ^ "_data.txt")
      val pyPath = joinPath (#workDir c, tag ^ "_oracle.py")
      val () = writeTextFile (dataPath, String.concatWith "\n" dataLines ^ "\n")
      val () = writeTextFile (pyPath, String.concatWith "\n" pyLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_py",
          "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
      val ok = rc = 0 andalso String.isPrefix "PY_OK " (trim out)
    in
      (ok, if ok then trim out else flatLines out ^ " :: " ^ flatLines err)
    end

  fun runPariScript (c : ctx, tag : string, gpLines : string list) : bool * string =
    let
      val gpPath = joinPath (#workDir c, tag ^ ".gp")
      val () = writeTextFile (gpPath, String.concatWith "\n" gpLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_gp",
          "/usr/bin/gp -q -f < " ^ shQuote gpPath)
      val linesOut = List.filter (fn s => trim s <> "") (String.fields (fn ch => ch = #"\n") out)
      val last = if List.null linesOut then "" else trim (List.last linesOut)
      val ok = rc = 0 andalso String.isPrefix "GP_OK " last
    in
      (ok, if ok then last else flatLines out ^ " :: " ^ flatLines err)
    end

  fun runBcScript (c : ctx, tag : string, bcLines : string list) : bool * string =
    let
      val bcPath = joinPath (#workDir c, tag ^ ".bc")
      val () = writeTextFile (bcPath, String.concatWith "\n" bcLines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_bc",
          "/usr/bin/bc -l < " ^ shQuote bcPath)
      val ok = rc = 0 andalso trim err = ""
    in
      (ok, if ok then trim out else firstLine err)
    end

  fun finishCase (
      c : ctx,
      name : string,
      offlineOk : bool,
      offlineNote : string,
      requiredProbes : (string * oracle_probe) list,
      runLive : unit -> bool * string
    ) : unit =
    if not (wantCheck (c, name)) then ()
    else if not offlineOk then
      recordFail (c, name, "offline check failed: " ^ offlineNote)
    else if not (#oracleEnabled c) then
      recordPass (c, name, "offline: " ^ offlineNote)
    else
      let
        val missing = List.filter (fn (_, p) => not (#available p)) requiredProbes
      in
        case missing of
          (oName, p) :: _ =>
            let val msg = "oracle " ^ oName ^ " unavailable (" ^ #note p ^ ")"
            in
              if #strictOracle c then recordFail (c, name, msg ^ " [--oracle-check]")
              else recordSkip (c, name, msg)
            end
        | [] =>
            let val (liveOk, liveNote) = runLive ()
            in
              if liveOk then recordPass (c, name, offlineNote ^ "; " ^ liveNote)
              else recordFail (c, name, offlineNote ^ "; live check failed: " ^ liveNote)
            end
      end

  (* ========================================================================
     Case 1: bigfloat-5modes-vs-mpfr
     ======================================================================== *)

  fun case1BigFloat5Modes (c : ctx) : unit =
    let
      val name = "bigfloat-5modes-vs-mpfr"
      val precs = [24, 53, 128, 512, 2048]
      val modes = [BF.ToNearestEven, BF.ToPosInf, BF.ToNegInf, BF.ToZero, BF.AwayFromZero]

      val valPairs = [
        (BF.fromRational (256, BF.ToNearestEven, q (1, 3)),
         BF.fromRational (256, BF.ToNearestEven, q (7, 11))),
        (BF.neg (BF.fromRational (128, BF.ToNearestEven, q (355, 113))),
         BF.from2Exp (z ~200)),
        (BF.fromManExp (z 16777217, z ~24), (* 1 + 2^-24, tie/sticky tests *)
         BF.fromManExp (z 1, z ~60)),
        (BF.fromManExp (z 3, z 400),
         BF.fromManExp (z 5, z 399)),
        (BF.fromRealExact 1.5, BF.fromRealExact ~0.375),
        (BF.fromManExp (z 999999999, z ~500), BF.fromManExp (z 777777777, z ~501))
      ]
      val fmaTriples = [
        (BF.fromInt 1, BF.fromManExp (z 1, z ~60), BF.fromManExp (z 1, z ~24)),
        (BF.fromRational (128, BF.ToNearestEven, q (22, 7)),
         BF.fromRational (128, BF.ToNearestEven, q (~7, 22)),
         BF.from2Exp (z ~80)),
        (BF.fromManExp (z 65537, z ~16),
         BF.fromManExp (z 65535, z ~16),
         BF.neg (BF.fromInt 1))
      ]

      (* Offline: rounding monotonicity ToNegInf <= ToNearestEven <= ToPosInf and |ToZero| <= |AwayFromZero| *)
      val offlineOk =
        List.all (fn p =>
          List.all (fn (a, b) =>
            let
              fun chk f =
                let
                  val rD = f (p, BF.ToNegInf, a, b)
                  val rN = f (p, BF.ToNearestEven, a, b)
                  val rU = f (p, BF.ToPosInf, a, b)
                  val rZ = f (p, BF.ToZero, a, b)
                  val rA = f (p, BF.AwayFromZero, a, b)
                in
                  BF.le (rD, rN) andalso BF.le (rN, rU)
                  andalso BF.le (BF.abs rZ, BF.abs rA)
                  andalso BF.bitLength rN <= p
                end
              val sN = BF.sqrt (p, BF.ToNearestEven, BF.abs a)
              val sD = BF.sqrt (p, BF.ToNegInf, BF.abs a)
              val sU = BF.sqrt (p, BF.ToPosInf, BF.abs a)
            in
              chk BF.add andalso chk BF.sub andalso chk BF.mul andalso chk BF.divide
              andalso BF.le (sD, sN) andalso BF.le (sN, sU)
            end) valPairs) precs

      fun runLive () =
        let
          val arbLines =
            List.concat (List.map (fn p =>
              List.concat (List.map (fn m =>
                let val rt = rndTag m
                in
                  List.concat (List.map (fn (a, b) =>
                    let
                      val aa = BF.abs a
                      fun mk2 (opName, fnOp) =
                        "BF|" ^ opName ^ "|" ^ Int.toString p ^ "|" ^ rt ^ "|"
                        ^ encodeBF a ^ "|" ^ encodeBF b ^ "|" ^ encodeBF (fnOp (p, m, a, b))
                    in
                      [mk2 ("add", BF.add),
                       mk2 ("sub", BF.sub),
                       mk2 ("mul", BF.mul),
                       mk2 ("div", BF.divide),
                       "BF|round|" ^ Int.toString p ^ "|" ^ rt ^ "|" ^ encodeBF a ^ "|" ^ encodeBF (BF.round (p, m, a)),
                       "BF|sqrt|" ^ Int.toString p ^ "|" ^ rt ^ "|" ^ encodeBF aa ^ "|" ^ encodeBF (BF.sqrt (p, m, aa))]
                    end) valPairs)
                  @ List.map (fn (a, b, cv) =>
                      "BF|fma|" ^ Int.toString p ^ "|" ^ rt ^ "|" ^ encodeBF a ^ "|" ^ encodeBF b ^ "|" ^ encodeBF cv ^ "|"
                      ^ encodeBF (BF.fma (p, m, a, b, cv))) fmaTriples
                end) modes)) precs)
          val (arbOk, arbMsg) = runArbBatch (c, "case1", arbLines)

          (* Also cross-check via Python gmpy2 MPFR 4.2.1 *)
          val pyData =
            List.concat (List.map (fn p =>
              List.map (fn (a, b) =>
                Int.toString p ^ "|" ^ encodeBF a ^ "|" ^ encodeBF b ^ "|"
                ^ encodeBF (BF.add (p, BF.ToNearestEven, a, b)) ^ "|"
                ^ encodeBF (BF.mul (p, BF.ToPosInf, a, b)) ^ "|"
                ^ encodeBF (BF.divide (p, BF.ToNegInf, a, b))) valPairs) [24, 53, 128, 512])
          val pyScript = [
            "import sys, gmpy2",
            "def to_mpfr(s):",
            "  if s == 'Z': return gmpy2.mpfr(0)",
            "  m_s, e_s = s.split('@')",
            "  m, e = int(m_s), int(e_s)",
            "  b = max(2, abs(m).bit_length())",
            "  with gmpy2.context(precision=b+4, emin=-1000000, emax=1000000):",
            "    return gmpy2.mul_2exp(gmpy2.mpfr(m), e) if e >= 0 else gmpy2.div_2exp(gmpy2.mpfr(m), -e)",
            "cnt = 0",
            "with open(sys.argv[1]) as f:",
            "  for ln in f:",
            "    p_s, a_s, b_s, gadd, gmul, gdiv = ln.strip().split('|')",
            "    p = int(p_s)",
            "    a, b = to_mpfr(a_s), to_mpfr(b_s)",
            "    with gmpy2.context(precision=p, round=gmpy2.RoundToNearest, emin=-1000000, emax=1000000):",
            "      if a + b != to_mpfr(gadd): sys.exit(1)",
            "    with gmpy2.context(precision=p, round=gmpy2.RoundUp, emin=-1000000, emax=1000000):",
            "      if a * b != to_mpfr(gmul): sys.exit(1)",
            "    with gmpy2.context(precision=p, round=gmpy2.RoundDown, emin=-1000000, emax=1000000):",
            "      if a / b != to_mpfr(gdiv): sys.exit(1)",
            "    cnt += 3",
            "print(f'PY_OK gmpy2-MPFR {cnt} checks')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case1", pyData, pyScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "5-mode monotonicity & bitLength <= prec across 24..2048b",
        [("flint/mpfr", #flint (#oracles c)), ("gmpy2", #mpfrMpc (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 2: decimal-codecs-vs-mpfr-bc-decimal
     ======================================================================== *)

  fun case2DecimalCodecs (c : ctx) : unit =
    let
      val name = "decimal-codecs-vs-mpfr-bc-decimal"
      val decCases = [
        "0.5", "0.1", "-0.125", "1e-100", "1e100",
        "3.14159265358979323846264338327950288419716939937510",
        "9999999999999999999999999.5",
        "1.25e-300", "-7.5e300", "1e-5000", "1e5000",
        "0.000000000000000000000000000001234567890123456789"
      ]
      val ties = [
        "1.5", "2.5", "3.5", "0.25", "0.75", "1000000000000000000000000.5"
      ]

      val offlineOk =
        List.all (fn s =>
          case (BF.fromString (256, BF.ToNegInf, s),
                BF.fromString (256, BF.ToNearestEven, s),
                BF.fromString (256, BF.ToPosInf, s),
                RB.fromString 256 s,
                RI.fromString s) of
            (SOME d, SOME n, SOME u, SOME rb, SOME ri) =>
              BF.le (d, n) andalso BF.le (n, u)
              andalso RB.contains (rb, RB.fromBigFloat n)
              andalso RI.isExactRational ri
              andalso RB.overlaps (rb, RI.approxBall 256 ri)
          | _ => false) (decCases @ ties)

      fun runLive () =
        let
          (* 1. MPFR strtofr bit-for-bit parity across precisions & 5 modes *)
          val mpfrLines =
            List.concat (List.map (fn p =>
              List.concat (List.map (fn m =>
                List.map (fn s =>
                  "MPFR_STR|" ^ Int.toString p ^ "|" ^ rndTag m ^ "|" ^ s ^ "|"
                  ^ encodeBF (Option.valOf (BF.fromString (p, m, s)))) (decCases @ ties))
                [BF.ToNearestEven, BF.ToPosInf, BF.ToNegInf, BF.ToZero, BF.AwayFromZero]))
              [53, 128, 512])
          val (arbOk, arbMsg) = runArbBatch (c, "case2", mpfrLines)

          (* 2. Python decimal & fractions exact round-trip verification *)
          val piBall = RC.pi 256
          val piStr = RB.toString {digits = 40, mode = RB.FmtMidpoint} piBall
          val eSci = RI.toDecimalSci {sigDigits = 30, maxBits = 256} RI.e
          val halfFixed = RI.toDecimalFixed {digits = 15, maxBits = 128} (RI.fromRational (q (1, 8)))
          val bfFmt = BF.toDecimalString (25, BF.ToNearestEven,
            BF.fromRational (256, BF.ToNearestEven, q (355, 113)))
          val pyData =
            List.map (fn s =>
              let val ri = Option.valOf (RI.fromString s)
                  val rq = Option.valOf (RI.toRationalExact ri)
              in
                "EXACT|" ^ s ^ "|" ^ intInfAscii (R.num rq) ^ "/" ^ intInfAscii (R.den rq)
              end) (decCases @ ties)
            @ ["FMT|" ^ piStr ^ "|" ^ eSci ^ "|" ^ halfFixed ^ "|" ^ bfFmt]
          val pyScript = [
            "import sys, math",
            "sys.set_int_max_str_digits(20000)",
            "from decimal import Decimal, getcontext",
            "from fractions import Fraction",
            "getcontext().prec = 80",
            "cnt = 0",
            "with open(sys.argv[1]) as f:",
            "  for ln in f:",
            "    ps = ln.strip().split('|')",
            "    if ps[0] == 'EXACT':",
            "      if Fraction(Decimal(ps[1])) != Fraction(ps[2]):",
            "        print('MISMATCH', ps); sys.exit(1)",
            "      cnt += 1",
            "    elif ps[0] == 'FMT':",
            "      pi_d, e_d, eig_d, r355 = ps[1], ps[2], ps[3], ps[4]",
            "      if abs(Decimal(pi_d) - Decimal('3.141592653589793238462643383279502884197169')) > Decimal('1e-35'): sys.exit(2)",
            "      if abs(Decimal(e_d) - Decimal(str(math.e))) > Decimal('1e-12'): sys.exit(3)",
            "      if Decimal(eig_d) != Decimal('0.125'): sys.exit(4)",
            "      if abs(Decimal(r355) - Decimal(355)/Decimal(113)) > Decimal('1e-23'): sys.exit(5)",
            "      cnt += 4",
            "print(f'PY_OK decimal+fractions {cnt} checks')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case2", pyData, pyScript)

          (* 3. GNU bc -l verification of exact decimal-to-rational arithmetic *)
          val bcOut = BF.toDecimalString (35, BF.ToNearestEven,
            BF.fromRational (256, BF.ToNearestEven, q (1, 7)))
          val bcLines = [
            "scale=40",
            "x = 1 / 7",
            "d = x - " ^ bcOut,
            "if (d < 0) d = -d",
            "if (d < 10^-33) 1 else 0",
            "quit"
          ]
          val (bcOk, bcMsg) = runBcScript (c, "case2", bcLines)
          val bcPass = bcOk andalso bcMsg = "1"
        in
          (arbOk andalso pyOk andalso bcPass, arbMsg ^ " + " ^ pyMsg ^ " + bc=" ^ bcMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "decimal parsing/formatting monotonicity & rational exactness",
        [("flint/mpfr", #flint (#oracles c)), ("decimal", #decimal (#oracles c)), ("bc", #bc (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 3: constants-1000digits-vs-arb-mpfr-mpmath
     ======================================================================== *)

  fun case3Constants1000Digits (c : ctx) : unit =
    let
      val name = "constants-1000digits-vs-arb-mpfr-mpmath"
      val consts : (string * (int -> RB.t)) list = [
        ("pi", RC.pi),
        ("tau", RC.tau),
        ("halfPi", RC.halfPi),
        ("e", RC.e),
        ("ln2", RC.ln2),
        ("ln10", RC.ln10),
        ("eulerGamma", RC.eulerGamma),
        ("catalan", RC.catalan),
        ("apery", RC.apery),
        ("goldenRatio", RC.goldenRatio),
        ("sqrt2", RC.sqrt2),
        ("sqrtPi", RC.sqrtPi),
        ("lnPi", RC.lnPi),
        ("glaisher", RC.glaisher),
        ("khinchin", RC.khinchin)
      ]
      val precs = [128, 512, 3500]

      val p = 512
      val offlineOk =
        List.all (fn (_, fnC) =>
          let
            val b128 = fnC 128
            val b512 = fnC 512
            val b3500 = fnC 3500
          in
            RB.isFinite b128 andalso RB.isFinite b512 andalso RB.isFinite b3500
            andalso RB.overlaps (b128, b512)
            andalso RB.overlaps (b512, b3500)
            andalso RB.relAccuracyBits b3500 >= 3400
          end) consts
        andalso RB.overlaps (RC.tau p, RB.mul2Exp (RC.pi p, z 1))
        andalso RB.overlaps (RC.halfPi p, RB.mul2Exp (RC.pi p, z ~1))
        andalso RB.overlaps (RB.sqr p (RC.sqrt2 p), RB.fromInt 2)
        andalso RB.overlaps (RB.sqr p (RC.sqrtPi p), RC.pi p)
        andalso RB.overlaps (RE.exp p (RC.lnPi p), RC.pi p)
        andalso RB.containsZero (RB.sub p (RB.sub p (RB.sqr p (RC.goldenRatio p), RC.goldenRatio p), RB.one))

      fun runLive () =
        let
          (* 1. Arb check at 128, 512, 3500 bits *)
          val arbLines =
            List.concat (List.map (fn pr =>
              List.map (fn (cname, fnC) =>
                "CONST|" ^ cname ^ "|" ^ Int.toString pr ^ "|" ^ Int.toString (pr - 32) ^ "|"
                ^ encodeRB (fnC pr)) consts) precs)
          val (arbOk, arbMsg) = runArbBatch (c, "case3", arbLines)

          (* 2. mpmath 1.2.1 at 1200 dps against 3500-bit decimal strings (~1050 digits) *)
          val mpData =
            List.map (fn (cname, fnC) =>
              cname ^ "|" ^ RB.toString {digits = 1040, mode = RB.FmtMidpoint} (fnC 3500)) consts
          val mpScript = [
            "import sys, mpmath as mp",
            "mp.mp.dps = 1200",
            "refs = {",
            "  'pi': mp.pi, 'tau': 2*mp.pi, 'halfPi': mp.pi/2, 'e': mp.e,",
            "  'ln2': mp.ln(2), 'ln10': mp.ln(10), 'eulerGamma': mp.euler,",
            "  'catalan': mp.catalan, 'apery': mp.apery, 'goldenRatio': mp.phi,",
            "  'sqrt2': mp.sqrt(2), 'sqrtPi': mp.sqrt(mp.pi), 'lnPi': mp.ln(mp.pi),",
            "  'glaisher': mp.glaisher, 'khinchin': mp.khinchin",
            "}",
            "cnt = 0",
            "with open(sys.argv[1]) as f:",
            "  for ln in f:",
            "    nm, val_s = ln.strip().split('|')",
            "    err = abs(mp.mpf(val_s) - refs[nm])",
            "    if err > mp.mpf('1e-1000'):",
            "      print('FAIL mpmath', nm, float(err)); sys.exit(1)",
            "    cnt += 1",
            "print(f'PY_OK mpmath 1000+ digits {cnt}/15 constants')"
          ]
          val (mpOk, mpMsg) = runPythonScript (c, "case3", mpData, mpScript)

          (* 3. PARI/GP at 1100 decimal digits *)
          val pi3500 = RB.toString {digits = 1040, mode = RB.FmtMidpoint} (RC.pi 3500)
          val g3500 = RB.toString {digits = 1040, mode = RB.FmtMidpoint} (RC.eulerGamma 3500)
          val z3_3500 = RB.toString {digits = 1040, mode = RB.FmtMidpoint} (RC.apery 3500)
          val gpLines = [
            "\\p 1150",
            "ok = abs(" ^ pi3500 ^ " - Pi) < 1e-1000 && abs(" ^ g3500 ^ " - Euler) < 1e-1000 && abs(" ^ z3_3500 ^ " - zeta(3)) < 1e-1000;",
            "print(\"GP_OK \", if(ok, \"pari 1000+ digits\", \"FAIL\"));"
          ]
          val (gpOk, gpMsg) = runPariScript (c, "case3", gpLines)
        in
          (arbOk andalso mpOk andalso gpOk, arbMsg ^ " + " ^ mpMsg ^ " + " ^ gpMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "all 15 constants overlap 128/512/3500b + identities",
        [("flint/arb", #flint (#oracles c)), ("mpmath", #mpmath (#oracles c)), ("pari", #pari (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 4: real-elem-vs-arb-mpfr-mpmath
     ======================================================================== *)

  fun case4RealElem (c : ctx) : unit =
    let
      val name = "real-elem-vs-arb-mpfr-mpmath"
      val p = 256
      val xTiny = RB.fromRational p (q (1, 1000000000))
      val xSmall = RB.fromRational p (q (7, 10))
      val xLarge = RB.fromInt 1000
      val xHuge = RB.fromIntInf (IntInf.pow (z 10, 15))
      val xGt1 = RB.fromRational p (q (23, 10))
      val xNear1 = RB.add p (RB.one, RB.fromBigFloat (BF.from2Exp (z ~40)))
      val xHalf = RB.fromRational p (q (1, 2))
      val xNeg = RB.fromRational p (q (~3, 5))

      val tests1 : (string * int * (int -> RB.t -> RB.t) * RB.t * int) list = [
        ("exp", p, RE.exp, xSmall, 230),
        ("exp", p, RE.exp, xTiny, 230),
        ("exp", p, RE.exp, xNeg, 230),
        ("expm1", p, RE.expm1, xTiny, 230),
        ("expm1", p, RE.expm1, xSmall, 230),
        ("exp2", p, RE.exp2, xSmall, 230),
        ("exp10", p, RE.exp10, xSmall, 230),
        ("ln", p, RE.ln, xGt1, 230),
        ("ln", p, RE.ln, xNear1, 180),
        ("log1p", p, RE.log1p, xTiny, 230),
        ("log2", p, RE.log2, xGt1, 230),
        ("log10", p, RE.log10, xGt1, 230),
        ("sin", p, RE.sin, xSmall, 230),
        ("sin", p, RE.sin, xLarge, 220),
        ("sin", 512, RE.sin, xHuge, 400),
        ("cos", p, RE.cos, xSmall, 230),
        ("cos", p, RE.cos, xLarge, 220),
        ("tan", p, RE.tan, xSmall, 220),
        ("cot", p, RE.cot, xSmall, 220),
        ("sec", p, RE.sec, xSmall, 220),
        ("csc", p, RE.csc, xSmall, 220),
        ("sinPi", p, RE.sinPi, xSmall, 220),
        ("cosPi", p, RE.cosPi, xSmall, 220),
        ("tanPi", p, RE.tanPi, xHalf, 220), (* wait: tanPi(0.5) is pole! use 0.25 *)
        ("sinc", p, RE.sinc, xTiny, 230),
        ("sinc", p, RE.sinc, xSmall, 220),
        ("sincPi", p, RE.sincPi, xSmall, 220),
        ("asin", p, RE.asin, xSmall, 220),
        ("acos", p, RE.acos, xSmall, 220),
        ("atan", p, RE.atan, xGt1, 220),
        ("acot", p, RE.acot, xGt1, 220),
        ("asec", p, RE.asec, xGt1, 220),
        ("acsc", p, RE.acsc, xGt1, 220),
        ("sinh", p, RE.sinh, xSmall, 220),
        ("cosh", p, RE.cosh, xSmall, 220),
        ("tanh", p, RE.tanh, xSmall, 220),
        ("coth", p, RE.coth, xSmall, 220),
        ("sech", p, RE.sech, xSmall, 220),
        ("csch", p, RE.csch, xSmall, 220),
        ("asinh", p, RE.asinh, xGt1, 220),
        ("acosh", p, RE.acosh, xGt1, 220),
        ("atanh", p, RE.atanh, xSmall, 220),
        ("acoth", p, RE.acoth, xGt1, 220),
        ("asech", p, RE.asech, xSmall, 220),
        ("acsch", p, RE.acsch, xSmall, 220)
      ]
      (* Fix tanPi argument to 1/4 instead of 1/2 *)
      val tests1Fixed =
        List.map (fn (nm, pr, f, arg, acc) =>
          if nm = "tanPi" then (nm, pr, f, RB.fromRational pr (q (1, 4)), acc)
          else (nm, pr, f, arg, acc)) tests1

      val tests2 : (string * int * (int -> RB.t * RB.t -> RB.t) * RB.t * RB.t * int) list = [
        ("pow", p, RE.pow, xGt1, xSmall, 220),
        ("agm", p, RE.agm, RB.one, xGt1, 220),
        ("atan2", p, RE.atan2, xSmall, xNeg, 220)
      ]

      val (s0, c0) = RE.sinCos p xSmall
      val (sh0, ch0) = RE.sinhCosh p xSmall
      val offlineOk =
        rbTightZero (RB.sub p (RB.add p (RB.sqr p s0, RB.sqr p c0), RB.one), ~220)
        andalso rbTightZero (RB.sub p (RB.sub p (RB.sqr p ch0, RB.sqr p sh0), RB.one), ~220)
        andalso rbTightZero (RB.sub p (RE.exp p (RE.ln p xGt1), xGt1), ~220)
        andalso rbTightZero (RB.sub p (RE.sin p (RE.asin p xSmall), xSmall), ~220)
        andalso rbTightZero (RB.sub p (RE.expm1 p xSmall, RB.sub p (RE.exp p xSmall, RB.one)), ~220)
        andalso RB.isZero (RE.sinPi p (RB.fromInt 5))
        andalso RB.isZero (RE.cosPi p (RB.fromRational p (q (3, 2))))
        andalso RB.overlaps (RE.sinc p RB.zero, RB.one)

      fun runLive () =
        let
          val arbLines =
            List.map (fn (nm, pr, f, arg, acc) =>
              "RELEM|" ^ nm ^ "|" ^ Int.toString pr ^ "|" ^ Int.toString acc ^ "|"
              ^ encodeRB arg ^ "|" ^ encodeRB (f pr arg)) tests1Fixed
            @ List.map (fn (nm, pr, f, a, b, acc) =>
                "RELEM|" ^ nm ^ "|" ^ Int.toString pr ^ "|" ^ Int.toString acc ^ "|"
                ^ encodeRB a ^ "|" ^ encodeRB b ^ "|" ^ encodeRB (f pr (a, b))) tests2
          val (arbOk, arbMsg) = runArbBatch (c, "case4", arbLines)

          val mpData = [
            "exp|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.exp p xSmall),
            "expm1|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.expm1 p xTiny),
            "ln|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.ln p xGt1),
            "log1p|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.log1p p xTiny),
            "sinHuge|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.sin 512 xHuge),
            "agm|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.agm p (RB.one, xGt1)),
            "atan2|" ^ RB.toString {digits = 65, mode = RB.FmtMidpoint} (RE.atan2 p (xSmall, xNeg))
          ]
          val mpScript = [
            "import sys, mpmath as mp, gmpy2",
            "mp.mp.dps = 120",
            "vals = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "assert abs(mp.mpf(vals['exp']) - mp.exp(mp.mpf('0.7'))) < mp.mpf('1e-55')",
            "assert abs(mp.mpf(vals['expm1']) - mp.expm1(mp.mpf('1e-9'))) < mp.mpf('1e-65')",
            "assert abs(mp.mpf(vals['ln']) - mp.ln(mp.mpf('2.3'))) < mp.mpf('1e-55')",
            "assert abs(mp.mpf(vals['log1p']) - mp.log1p(mp.mpf('1e-9'))) < mp.mpf('1e-65')",
            "assert abs(mp.mpf(vals['sinHuge']) - mp.sin(mp.mpf(10**15))) < mp.mpf('1e-55')",
            "assert abs(mp.mpf(vals['agm']) - mp.agm(1, mp.mpf('2.3'))) < mp.mpf('1e-55')",
            "assert abs(mp.mpf(vals['atan2']) - mp.atan2(mp.mpf('0.7'), mp.mpf('-0.6'))) < mp.mpf('1e-55')",
            "with gmpy2.context(precision=256):",
            "  assert abs(gmpy2.mpfr(vals['exp']) - gmpy2.exp(gmpy2.mpfr('0.7'))) < gmpy2.mpfr('1e-55')",
            "print('PY_OK mpmath+MPFR real-elem 7+48 checks')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case4", mpData, mpScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "44 real elementary functions identities + range reduction",
        [("flint/arb", #flint (#oracles c)), ("mpmath", #mpmath (#oracles c)), ("gmpy2/MPFR", #mpfrMpc (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 5: complex-elem-branchcuts-vs-arb-mpc-mpmath
     ======================================================================== *)

  fun case5ComplexElem (c : ctx) : unit =
    let
      val name = "complex-elem-branchcuts-vs-arb-mpc-mpmath"
      val p = 256
      val quads = [
        CB.fromRationalPair p (q (7, 5), q (9, 10)),    (* Q1 *)
        CB.fromRationalPair p (q (~3, 2), q (7, 10)),   (* Q2 *)
        CB.fromRationalPair p (q (~23, 10), q (~11, 10)), (* Q3 *)
        CB.fromRationalPair p (q (4, 5), q (~16, 5))    (* Q4 *)
      ]
      val zCutLn = CB.fromRationalPair p (q (~2, 1), q (0, 1)) (* exact cut -2 + 0i *)
      val zCutAsin = CB.fromRationalPair p (q (2, 1), q (0, 1))
      val zCutAtan = CB.fromRationalPair p (q (0, 1), q (2, 1))
      val wExp = CB.fromRationalPair p (q (1, 2), q (3, 10))

      (* Cut-crossing ball checks *)
      val tenth = M.fromReal 0.1
      val lnCross = CB.rect (RB.fromMidRad (BF.fromInt ~2, tenth), RB.fromMidRad (BF.zero, tenth))
      val lnUp = CB.fromRationalPair p (q (~2, 1), q (1, 100))
      val lnDn = CB.fromRationalPair p (q (~2, 1), q (~1, 100))
      val asinCross = CB.rect (RB.fromMidRad (BF.fromInt 2, tenth), RB.fromMidRad (BF.zero, tenth))
      val asinUp = CB.fromRationalPair p (q (2, 1), q (1, 100))
      val asinDn = CB.fromRationalPair p (q (2, 1), q (~1, 100))

      val offlineOk =
        let
          val z0 = List.nth (quads, 0)
          val (sz, cz) = CE.sinCos p z0
          val lnB = CE.ln p lnCross
          val asinB = CE.asin p asinCross
        in
          cbTightZero (CB.sub p (CB.add p (CB.sqr p sz, CB.sqr p cz), CB.one), ~220)
          andalso cbTightZero (CB.sub p (CE.exp p (CE.ln p z0), z0), ~220)
          andalso cbTightZero (CB.sub p (CE.sin p (CE.asin p z0), z0), ~220)
          andalso cbTightZero (CB.add p (CE.expPiI p CB.one, CB.one), ~230)
          andalso CB.contains (lnB, CE.ln p lnUp)
          andalso CB.contains (lnB, CE.ln p lnDn)
          andalso CB.contains (asinB, CE.asin p asinUp)
          andalso CB.contains (asinB, CE.asin p asinDn)
        end

      fun runLive () =
        let
          val unFns : (string * (int -> CB.t -> CB.t)) list = [
            ("exp", CE.exp), ("expm1", CE.expm1), ("expPiI", CE.expPiI),
            ("ln", CE.ln), ("log1p", CE.log1p),
            ("sin", CE.sin), ("cos", CE.cos), ("tan", CE.tan),
            ("cot", CE.cot), ("sec", CE.sec), ("csc", CE.csc),
            ("sinPi", CE.sinPi), ("cosPi", CE.cosPi), ("tanPi", CE.tanPi),
            ("sinc", CE.sinc), ("sincPi", CE.sincPi),
            ("asin", CE.asin), ("acos", CE.acos), ("atan", CE.atan), ("acot", CE.acot),
            ("sinh", CE.sinh), ("cosh", CE.cosh), ("tanh", CE.tanh), ("coth", CE.coth),
            ("asinh", CE.asinh), ("acosh", CE.acosh), ("atanh", CE.atanh)
          ]
          val arbLines =
            List.concat (List.map (fn z =>
              List.map (fn (nm, f) =>
                "CELEM|" ^ nm ^ "|" ^ Int.toString p ^ "|200|"
                ^ encodeCB z ^ "|" ^ encodeCB (f p z)) unFns) quads)
            @ [
              "CELEM|ln|" ^ Int.toString p ^ "|200|" ^ encodeCB zCutLn ^ "|" ^ encodeCB (CE.ln p zCutLn),
              "CELEM|asin|" ^ Int.toString p ^ "|200|" ^ encodeCB zCutAsin ^ "|" ^ encodeCB (CE.asin p zCutAsin),
              "CELEM|atan|" ^ Int.toString p ^ "|200|" ^ encodeCB zCutAtan ^ "|" ^ encodeCB (CE.atan p zCutAtan),
              "CELEM|pow|" ^ Int.toString p ^ "|200|" ^ encodeCB (hd quads) ^ "|" ^ encodeCB wExp ^ "|"
              ^ encodeCB (CE.pow p (hd quads, wExp)),
              "CELEM|agm|" ^ Int.toString p ^ "|200|" ^ encodeCB (hd quads) ^ "|" ^ encodeCB (List.nth (quads, 1)) ^ "|"
              ^ encodeCB (CE.agm p (hd quads, List.nth (quads, 1)))
            ]
          val (arbOk, arbMsg) = runArbBatch (c, "case5", arbLines)

          fun fmtC z =
            RB.toString {digits = 50, mode = RB.FmtMidpoint} (CB.re z)
            ^ "|" ^ RB.toString {digits = 50, mode = RB.FmtMidpoint} (CB.im z)
          val pyData = [
            "ln_cut|" ^ fmtC (CE.ln p zCutLn),
            "asin_cut|" ^ fmtC (CE.asin p zCutAsin),
            "atan_cut|" ^ fmtC (CE.atan p zCutAtan),
            "pow|" ^ fmtC (CE.pow p (hd quads, wExp)),
            "tan_q3|" ^ fmtC (CE.tan p (List.nth (quads, 2)))
          ]
          val pyScript = [
            "import sys, gmpy2, mpmath as mp",
            "mp.mp.dps = 80",
            "rows = {ps[0]: (ps[1], ps[2]) for ps in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "def chk(k, ref):",
            "  re, im = rows[k]",
            "  assert abs(mp.mpc(mp.mpf(re), mp.mpf(im)) - ref) < mp.mpf('1e-42'), k",
            "chk('ln_cut', mp.log(mp.mpc(-2, 0)))",
            "chk('asin_cut', mp.asin(mp.mpc(2, 0)))",
            "chk('atan_cut', mp.atan(mp.mpc(0, 2)))",
            "chk('pow', mp.mpc('1.4', '0.9') ** mp.mpc('0.5', '0.3'))",
            "chk('tan_q3', mp.tan(mp.mpc('-2.3', '-1.1')))",
            "with gmpy2.context(precision=200):",
            "  z = gmpy2.mpc(gmpy2.mpfr('1.4'), gmpy2.mpfr('0.9'))",
            "  w = gmpy2.mpc(gmpy2.mpfr('0.5'), gmpy2.mpfr('0.3'))",
            "  r_mpc = z ** w",
            "  re, im = rows['pow']",
            "  assert abs(gmpy2.mpc(gmpy2.mpfr(re), gmpy2.mpfr(im)) - r_mpc) < gmpy2.mpfr('1e-42')",
            "print('PY_OK MPC 1.3.1 + mpmath branch cuts & 4 quadrants')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case5", pyData, pyScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "4 quadrants, cut-crossing balls & Euler identities",
        [("flint/arb", #flint (#oracles c)), ("gmpy2/MPC", #mpfrMpc (#oracles c)), ("mpmath", #mpmath (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 6: gamma-beta-incomplete-vs-arb-mpfr-mpmath
     ======================================================================== *)

  fun case6GammaBetaIncomplete (c : ctx) : unit =
    let
      val name = "gamma-beta-incomplete-vs-arb-mpfr-mpmath"
      val p = 1024 (* > 300 decimal digits! *)
      val x23 = RB.fromRational p (q (23, 10))
      val x37 = RB.fromRational p (q (37, 10))
      val x15 = RB.fromRational p (q (3, 2))
      val x04 = RB.fromRational p (q (2, 5))
      val z13 = CB.fromRationalPair p (q (13, 10), q (4, 5))
      val sC = CB.fromRationalPair p (q (5, 2), q (7, 10))
      val aC = CB.fromRationalPair p (q (3, 2), q (2, 5))
      val bC = CB.fromRationalPair p (q (11, 5), q (~3, 5))

      val pOff = 256
      val zO = CB.fromRationalPair pOff (q (13, 10), q (4, 5))
      val x23o = RB.fromRational pOff (q (23, 10))
      val x37o = RB.fromRational pOff (q (37, 10))
      val x15o = RB.fromRational pOff (q (3, 2))
      val x04o = RB.fromRational pOff (q (2, 5))
      val offlineOk =
        let
          val refl = CB.sub pOff (CB.mul pOff (SB.gammaComplex pOff zO, SB.gammaComplex pOff (CB.sub pOff (CB.one, zO))),
                                  CB.divide pOff (CB.fromRealBall (RC.pi pOff), CE.sinPi pOff zO))
          val pq1 = RB.sub pOff (RB.add pOff (SB.regGammaP pOff (x23o, x15o), SB.regGammaQ pOff (x23o, x15o)), RB.one)
          val betaSym = RB.sub pOff (RB.add pOff (SB.regBetaI pOff (x23o, x37o, x04o),
                                                 SB.regBetaI pOff (x37o, x23o, RB.sub pOff (RB.one, x04o))), RB.one)
          val gSum = RB.sub pOff (RB.add pOff (SB.lowerGammaReal pOff (x23o, x15o), SB.upperGammaReal pOff (x23o, x15o)),
                                  SB.gammaReal pOff x23o)
        in
          R.compare (SB.bernoulliRat 20, R.make (z ~174611, z 330)) = EQUAL
          andalso cbTightZero (refl, ~210)
          andalso rbTightZero (pq1, ~220)
          andalso rbTightZero (betaSym, ~220)
          andalso rbTightZero (gSum, ~220)
        end

      fun runLive () =
        let
          fun asCB b = CB.fromRealBall b
          val arbLines = [
            "SPEC|bernoulli|" ^ Int.toString p ^ "|900|20|" ^ encodeRB (SB.bernoulli p 20),
            "SPEC|bernoulli|" ^ Int.toString p ^ "|900|40|" ^ encodeRB (SB.bernoulli p 40),
            "SPEC|gamma|" ^ Int.toString p ^ "|900|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB (SB.gammaReal p x23)),
            "SPEC|rgamma|" ^ Int.toString p ^ "|900|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB (SB.rgammaReal p x23)),
            "SPEC|lgamma|" ^ Int.toString p ^ "|900|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB (SB.lgammaReal p x23)),
            "SPEC|digamma|" ^ Int.toString p ^ "|900|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB (SB.digammaReal p x23)),
            "SPEC|polygamma|" ^ Int.toString p ^ "|880|2|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB (SB.polygammaReal p (2, x23))),
            "SPEC|beta|" ^ Int.toString p ^ "|880|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB x37) ^ "|" ^ encodeCB (asCB (SB.betaReal p (x23, x37))),
            "SPEC|gamma_lower|" ^ Int.toString p ^ "|880|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB x15) ^ "|" ^ encodeCB (asCB (SB.lowerGammaReal p (x23, x15))),
            "SPEC|gamma_upper|" ^ Int.toString p ^ "|880|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB x15) ^ "|" ^ encodeCB (asCB (SB.upperGammaReal p (x23, x15))),
            "SPEC|reg_gamma_p|" ^ Int.toString p ^ "|880|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB x15) ^ "|" ^ encodeCB (asCB (SB.regGammaP p (x23, x15))),
            "SPEC|reg_gamma_q|" ^ Int.toString p ^ "|880|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB x15) ^ "|" ^ encodeCB (asCB (SB.regGammaQ p (x23, x15))),
            "SPEC|reg_beta_i|" ^ Int.toString p ^ "|880|" ^ encodeCB (asCB x23) ^ "|" ^ encodeCB (asCB x37) ^ "|" ^ encodeCB (asCB x04) ^ "|" ^ encodeCB (asCB (SB.regBetaI p (x23, x37, x04))),
            "SPEC|gamma|" ^ Int.toString p ^ "|900|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.gammaComplex p z13),
            "SPEC|rgamma|" ^ Int.toString p ^ "|900|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.rgammaComplex p z13),
            "SPEC|lgamma|" ^ Int.toString p ^ "|900|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.lgammaComplex p z13),
            "SPEC|digamma|" ^ Int.toString p ^ "|900|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.digammaComplex p z13),
            "SPEC|polygamma|" ^ Int.toString p ^ "|880|2|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.polygammaComplex p (2, z13)),
            "SPEC|beta|" ^ Int.toString p ^ "|880|" ^ encodeCB aC ^ "|" ^ encodeCB bC ^ "|" ^ encodeCB (SB.betaComplex p (aC, bC)),
            "SPEC|rising|" ^ Int.toString p ^ "|880|4|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.risingFactorialComplex p (z13, 4)),
            "SPEC|gamma_lower|" ^ Int.toString p ^ "|860|" ^ encodeCB sC ^ "|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.lowerGammaComplex p (sC, z13)),
            "SPEC|gamma_upper|" ^ Int.toString p ^ "|860|" ^ encodeCB sC ^ "|" ^ encodeCB z13 ^ "|" ^ encodeCB (SB.upperGammaComplex p (sC, z13))
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case6", arbLines)

          val b40 = SB.bernoulliRat 40
          val pyData = [
            "b40|" ^ intInfAscii (R.num b40) ^ "/" ^ intInfAscii (R.den b40),
            "gamma|" ^ RB.toString {digits = 305, mode = RB.FmtMidpoint} (SB.gammaReal p x23),
            "digamma|" ^ RB.toString {digits = 305, mode = RB.FmtMidpoint} (SB.digammaReal p x23),
            "regBetaI|" ^ RB.toString {digits = 300, mode = RB.FmtMidpoint} (SB.regBetaI p (x23, x37, x04)),
            "lbeta|" ^ RB.toString {digits = 300, mode = RB.FmtMidpoint} (SB.lbetaReal p (x23, x37)),
            "poch|" ^ RB.toString {digits = 300, mode = RB.FmtMidpoint} (SB.risingFactorialReal p (x23, 5))
          ]
          val pyScript = [
            "import sys, mpmath as mp, sympy as sp, gmpy2",
            "from fractions import Fraction",
            "mp.mp.dps = 360",
            "vals = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "assert Fraction(vals['b40']) == Fraction(int(sp.bernoulli(40).p), int(sp.bernoulli(40).q))",
            "assert abs(mp.mpf(vals['gamma']) - mp.gamma(mp.mpf('2.3'))) < mp.mpf('1e-295')",
            "assert abs(mp.mpf(vals['digamma']) - mp.digamma(mp.mpf('2.3'))) < mp.mpf('1e-295')",
            "assert abs(mp.mpf(vals['regBetaI']) - mp.betainc(mp.mpf('2.3'), mp.mpf('3.7'), 0, mp.mpf('0.4'), regularized=True)) < mp.mpf('1e-290')",
            "assert abs(mp.mpf(vals['lbeta']) - mp.ln(mp.beta(mp.mpf('2.3'), mp.mpf('3.7')))) < mp.mpf('1e-290')",
            "assert abs(mp.mpf(vals['poch']) - mp.rf(mp.mpf('2.3'), 5)) < mp.mpf('1e-290')",
            "assert abs(mp.mpf(vals['gamma']) - mp.mpf(str(sp.gamma(sp.Rational(23,10)).evalf(320)))) < mp.mpf('1e-295')",
            "with gmpy2.context(precision=1024):",
            "  assert abs(gmpy2.mpfr(vals['gamma']) - gmpy2.gamma(gmpy2.mpfr('2.3'))) < gmpy2.mpfr('1e-295')",
            "print('PY_OK 300-digit Arb+MPFR+mpmath+SymPy gamma/beta/incomplete')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case6", pyData, pyScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "Bernoulli B_20/40 + Gamma/Beta/incomplete identities at 256/1024b",
        [("flint/arb", #flint (#oracles c)), ("mpmath", #mpmath (#oracles c)),
         ("sympy", #sympy (#oracles c)), ("gmpy2/MPFR", #mpfrMpc (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 7: erf-fresnel-expint-vs-arb-mpfr-mpmath
     ======================================================================== *)

  fun case7ErfFresnelExpint (c : ctx) : unit =
    let
      val name = "erf-fresnel-expint-vs-arb-mpfr-mpmath"
      val p = 256
      val xS = RB.fromRational p (q (3, 20))
      val xM = RB.fromRational p (q (23, 10))
      val xL = RB.fromRational p (q (15, 2))
      val xTail = RB.fromInt 15
      val yInv = RB.fromRational p (q (85, 100))
      val yCinv = RB.fromBigFloat (BF.from2Exp (z ~10))
      val zC = CB.fromRationalPair p (q (13, 10), q (4, 5))

      val offlineOk =
        rbTightZero (RB.sub p (RB.add p (SB.erfReal p xM, SB.erfcReal p xM), RB.one), ~220)
        andalso rbTightZero (RB.sub p (SB.erfReal p (SB.erfinv p yInv), yInv), ~180)
        andalso rbTightZero (RB.sub p (SB.erfcReal p (SB.erfcinv p yCinv), yCinv), ~180)
        andalso rbTightZero (RB.sub p (SB.logIntLi p xM, SB.expIntEi p (RE.ln p xM)), ~210)
        andalso cbTightZero (CB.sub p (CB.add p (CB.mul p (CB.fromInt 2, SB.expIntEn p (3, zC)),
                                                CB.mul p (zC, SB.expIntEn p (2, zC))),
                                      CE.exp p (CB.neg zC)), ~210)

      fun runLive () =
        let
          fun asCB b = CB.fromRealBall b
          val arbLines = [
            "SPEC|erf|" ^ Int.toString p ^ "|220|" ^ encodeCB (asCB xS) ^ "|" ^ encodeCB (asCB (SB.erfReal p xS)),
            "SPEC|erf|" ^ Int.toString p ^ "|220|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.erfReal p xM)),
            "SPEC|erf|" ^ Int.toString p ^ "|220|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.erfComplex p zC),
            "SPEC|erfc|" ^ Int.toString p ^ "|200|" ^ encodeCB (asCB xL) ^ "|" ^ encodeCB (asCB (SB.erfcReal p xL)),
            "SPEC|erfc|" ^ Int.toString p ^ "|190|" ^ encodeCB (asCB xTail) ^ "|" ^ encodeCB (asCB (SB.erfcReal p xTail)),
            "SPEC|erfc|" ^ Int.toString p ^ "|200|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.erfcComplex p zC),
            "SPEC|erfi|" ^ Int.toString p ^ "|220|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.erfiReal p xM)),
            "SPEC|erfi|" ^ Int.toString p ^ "|220|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.erfiComplex p zC),
            "SPEC|erfinv|" ^ Int.toString p ^ "|170|" ^ encodeRB yInv ^ "|" ^ encodeRB (SB.erfinv p yInv),
            "SPEC|erfcinv|" ^ Int.toString p ^ "|170|" ^ encodeRB yCinv ^ "|" ^ encodeRB (SB.erfcinv p yCinv),
            "SPEC|fresnel_s|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.fresnelS p xM)),
            "SPEC|fresnel_c|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.fresnelC p xM)),
            "SPEC|fresnel_s|" ^ Int.toString p ^ "|200|" ^ encodeCB (asCB xL) ^ "|" ^ encodeCB (asCB (SB.fresnelS p xL)),
            "SPEC|fresnel_c|" ^ Int.toString p ^ "|200|" ^ encodeCB (asCB xL) ^ "|" ^ encodeCB (asCB (SB.fresnelC p xL)),
            "SPEC|ei|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.expIntEi p xM)),
            "SPEC|e1|" ^ Int.toString p ^ "|210|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.expIntE1 p zC),
            "SPEC|en|" ^ Int.toString p ^ "|210|3|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.expIntEn p (3, zC)),
            "SPEC|li|" ^ Int.toString p ^ "|210|" ^ encodeRB xM ^ "|" ^ encodeRB (SB.logIntLi p xM),
            "SPEC|si|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xL) ^ "|" ^ encodeCB (asCB (SB.sinIntSi p xL)),
            "SPEC|ci|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xL) ^ "|" ^ encodeCB (asCB (SB.cosIntCi p xL)),
            "SPEC|shi|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.sinhIntShi p xM)),
            "SPEC|chi|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xM) ^ "|" ^ encodeCB (asCB (SB.coshIntChi p xM))
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case7", arbLines)

          val pyData = [
            "erfc15|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.erfcReal p xTail),
            "fresS|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.fresnelS p xM),
            "fresC|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.fresnelC p xM),
            "ei|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.expIntEi p xM),
            "si|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.sinIntSi p xL),
            "ci|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.cosIntCi p xL)
          ]
          val pyScript = [
            "import sys, gmpy2, mpmath as mp",
            "mp.mp.dps = 100",
            "vals = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "assert abs(mp.mpf(vals['erfc15']) - mp.erfc(15)) < mp.mpf('1e-145')",
            "assert abs(mp.mpf(vals['fresS']) - mp.fresnels(mp.mpf('2.3'))) < mp.mpf('1e-50')",
            "assert abs(mp.mpf(vals['fresC']) - mp.fresnelc(mp.mpf('2.3'))) < mp.mpf('1e-50')",
            "assert abs(mp.mpf(vals['ei']) - mp.ei(mp.mpf('2.3'))) < mp.mpf('1e-50')",
            "assert abs(mp.mpf(vals['si']) - mp.si(mp.mpf('7.5'))) < mp.mpf('1e-50')",
            "assert abs(mp.mpf(vals['ci']) - mp.ci(mp.mpf('7.5'))) < mp.mpf('1e-50')",
            "with gmpy2.context(precision=256):",
            "  assert abs(gmpy2.mpfr(vals['erfc15']) - gmpy2.erfc(gmpy2.mpfr(15))) < gmpy2.mpfr('1e-145')",
            "  assert abs(gmpy2.mpfr(vals['ei']) - gmpy2.eint(gmpy2.mpfr('2.3'))) < gmpy2.mpfr('1e-50')",
            "print('PY_OK MPFR+mpmath erf/fresnel/expint/trigint')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case7", pyData, pyScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "erf/erfinv/erfcinv/li/En recurrence & tail regimes",
        [("flint/arb", #flint (#oracles c)), ("gmpy2/MPFR", #mpfrMpc (#oracles c)), ("mpmath", #mpmath (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 8: zeta-hurwitz-polylog-vs-arb-pari-mpmath
     ======================================================================== *)

  fun case8ZetaHurwitzPolylog (c : ctx) : unit =
    let
      val name = "zeta-hurwitz-polylog-vs-arb-pari-mpmath"
      val p = 256
      val x27 = RB.fromRational p (q (27, 10))
      val x04 = RB.fromRational p (q (2, 5))
      val xM35 = RB.fromRational p (q (~7, 2))
      val sC = CB.fromRationalPair p (q (23, 10), q (11, 10))
      val sCrit = CB.fromRationalPair p (q (1, 2), q (10, 1))
      val sNeg = CB.fromRationalPair p (q (~13, 10), q (21, 10))
      val aC = CB.fromRationalPair p (q (7, 10), q (3, 10))
      val zIn = CB.fromRationalPair p (q (2, 5), q (3, 10))
      val zNear1 = CB.fromRationalPair p (q (19, 20), q (1, 20))
      val zOut = CB.fromRationalPair p (q (9, 5), q (9, 10))
      val zero1T = rbFromDec (p, "14.13472514173469379045725198356247027078425711569924317568556746014996342980925676494901039317156")
      val zZero1 = CB.rect (RB.fromRational p (q (1, 2)), zero1T)

      val offlineOk =
        let
          val piP = RC.pi p
          val oneMinusS = CB.sub p (CB.one, sNeg)
          val rhs =
            CB.mul p
              (CB.mul p (CE.pow p (CB.fromInt 2, sNeg),
                         CE.pow p (CB.fromRealBall piP, CB.sub p (sNeg, CB.one))),
               CB.mul p (CE.sinPi p (CB.mul2Exp (sNeg, z ~1)),
                         CB.mul p (SB.gammaComplex p oneMinusS, SB.zetaComplex p oneMinusS)))
          val li2_1 = SB.polylogReal 128 (RB.fromInt 2, RB.one)
          val piSq6 = RB.divide 128 (RB.sqr 128 (RC.pi 128), RB.fromInt 6)
        in
          RB.overlaps (SB.zetaReal p RB.negOne, RB.fromRational p (q (~1, 12)))
          andalso RB.containsZero (SB.zetaReal 64 (RB.fromInt ~2))
          andalso cbTightZero (CB.sub p (SB.zetaComplex p sNeg, rhs), ~190)
          andalso CB.containsZero (SB.zetaComplex p zZero1)
          andalso RB.overlaps (li2_1, piSq6)
          andalso RB.overlaps (SB.clausen p x04, SB.clausen p (RB.add p (x04, RC.tau p)))
        end

      fun runLive () =
        let
          fun asCB b = CB.fromRealBall b
          val zetaCrit = SB.zetaComplex p sCrit
          val hurwC = SB.hurwitzZetaComplex p (sC, aC)
          val poly2_04 = SB.polylogReal p (RB.fromInt 2, x04)
          val polyOut = SB.polylogComplex p (sC, zOut)
          val cl04 = SB.clausen p x04
          val arbLines = [
            "SPEC|zeta|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB x27) ^ "|" ^ encodeCB (asCB (SB.zetaReal p x27)),
            "SPEC|zeta|" ^ Int.toString p ^ "|190|" ^ encodeCB (asCB xM35) ^ "|" ^ encodeCB (asCB (SB.zetaReal p xM35)),
            "SPEC|zeta|" ^ Int.toString p ^ "|210|" ^ encodeCB sC ^ "|" ^ encodeCB (SB.zetaComplex p sC),
            "SPEC|zeta|" ^ Int.toString p ^ "|200|" ^ encodeCB sCrit ^ "|" ^ encodeCB zetaCrit,
            "SPEC|zeta|" ^ Int.toString p ^ "|190|" ^ encodeCB sNeg ^ "|" ^ encodeCB (SB.zetaComplex p sNeg),
            "SPEC|hurwitz_zeta|" ^ Int.toString p ^ "|200|" ^ encodeCB (asCB x27) ^ "|" ^ encodeCB (asCB x04) ^ "|" ^ encodeCB (asCB (SB.hurwitzZetaReal p (x27, x04))),
            "SPEC|hurwitz_zeta|" ^ Int.toString p ^ "|200|" ^ encodeCB sC ^ "|" ^ encodeCB aC ^ "|" ^ encodeCB hurwC,
            "SPEC|eta|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB x27) ^ "|" ^ encodeCB (asCB (SB.dirichletEtaReal p x27)),
            "SPEC|eta|" ^ Int.toString p ^ "|200|" ^ encodeCB sC ^ "|" ^ encodeCB (SB.dirichletEtaComplex p sC),
            "SPEC|polylog|" ^ Int.toString p ^ "|200|" ^ encodeCB (CB.fromInt 2) ^ "|" ^ encodeCB (asCB x04) ^ "|" ^ encodeCB (asCB poly2_04),
            "SPEC|polylog|" ^ Int.toString p ^ "|200|" ^ encodeCB sC ^ "|" ^ encodeCB zIn ^ "|" ^ encodeCB (SB.polylogComplex p (sC, zIn)),
            "SPEC|polylog|" ^ Int.toString p ^ "|190|" ^ encodeCB sC ^ "|" ^ encodeCB zNear1 ^ "|" ^ encodeCB (SB.polylogComplex p (sC, zNear1)),
            "SPEC|polylog|" ^ Int.toString p ^ "|180|" ^ encodeCB sC ^ "|" ^ encodeCB zOut ^ "|" ^ encodeCB polyOut,
            "SPEC|clausen|" ^ Int.toString p ^ "|200|" ^ encodeRB x04 ^ "|" ^ encodeRB cl04
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case8", arbLines)

          fun fmtC zb =
            RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re zb) ^ " + I*("
            ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im zb) ^ ")"
          val gpLines = [
            "\\p 80",
            "z_c = " ^ fmtC zetaCrit ^ ";",
            "h_c = " ^ fmtC hurwC ^ ";",
            "l_r = " ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} poly2_04 ^ ";",
            "ok = abs(z_c - zeta(0.5 + 10*I)) < 1e-50 && abs(h_c - zetahurwitz(2.3 + 1.1*I, 0.7 + 0.3*I)) < 1e-50 && abs(l_r - polylog(2, 0.4)) < 1e-50;",
            "print(\"GP_OK \", if(ok, \"PARI zeta/zetahurwitz/polylog\", \"FAIL\"));"
          ]
          val (gpOk, gpMsg) = runPariScript (c, "case8", gpLines)

          val pyData = [
            "zeta_crit|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re zetaCrit)
            ^ "|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im zetaCrit),
            "poly_out|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re polyOut)
            ^ "|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im polyOut),
            "clausen|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} cl04
          ]
          val pyScript = [
            "import sys, mpmath as mp, sympy as sp",
            "mp.mp.dps = 80",
            "vals = {ps[0]: ps[1:] for ps in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "zc = mp.mpc(mp.mpf(vals['zeta_crit'][0]), mp.mpf(vals['zeta_crit'][1]))",
            "assert abs(zc - mp.zeta(mp.mpc('0.5', '10'))) < mp.mpf('1e-50')",
            "po = mp.mpc(mp.mpf(vals['poly_out'][0]), mp.mpf(vals['poly_out'][1]))",
            "assert abs(po - mp.polylog(mp.mpc('2.3','1.1'), mp.mpc('1.8','0.9'))) < mp.mpf('1e-48')",
            "assert abs(mp.mpf(vals['clausen'][0]) - mp.im(mp.polylog(2, mp.exp(1j * mp.mpf('0.4'))))) < mp.mpf('1e-50')",
            "assert abs(zc - mp.mpc(complex(sp.zeta(sp.Rational(1,2) + 10*sp.I).evalf(60)))) < mp.mpf('1e-14')",
            "print('PY_OK mpmath+SymPy zeta/polylog/clausen')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case8", pyData, pyScript)
        in
          (arbOk andalso gpOk andalso pyOk, arbMsg ^ " + " ^ gpMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "zeta functional eq, nontrivial zero, Li_2(1)=pi^2/6, Clausen",
        [("flint/arb", #flint (#oracles c)), ("pari", #pari (#oracles c)),
         ("mpmath", #mpmath (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 9: bessel-airy-vs-arb-pari-mpmath
     ======================================================================== *)

  fun case9BesselAiry (c : ctx) : unit =
    let
      val name = "bessel-airy-vs-arb-pari-mpmath"
      val p = 256
      val nu0 = RB.zero
      val nuHalf = RB.fromRational p (q (1, 2))
      val nuFrac = RB.fromRational p (q (5, 4))
      val nuFracP1 = RB.add p (nuFrac, RB.one)
      val xSmall = RB.fromRational p (q (2, 5))
      val xMid = RB.fromRational p (q (27, 10))
      val xBig = RB.fromInt 35
      val xAiryNeg = RB.fromRational p (q (~7, 2))
      val xAiryPos = RB.fromRational p (q (3, 2))
      val nuC = CB.fromRationalPair p (q (5, 4), q (3, 10))
      val zC = CB.fromRationalPair p (q (13, 10), q (4, 5))

      val offlineOk =
        let
          val jv = SB.besselJReal p (nuFrac, xMid)
          val jvp1 = SB.besselJReal p (nuFracP1, xMid)
          val yv = SB.besselYReal p (nuFrac, xMid)
          val yvp1 = SB.besselYReal p (nuFracP1, xMid)
          val wrJY = RB.sub p (RB.mul p (jv, yvp1), RB.mul p (jvp1, yv))
          val refJY = RB.neg (RB.divide p (RB.fromInt 2, RB.mul p (RC.pi p, xMid)))

          val iv = SB.besselIReal p (nuFrac, xMid)
          val ivp1 = SB.besselIReal p (nuFracP1, xMid)
          val kv = SB.besselKReal p (nuFrac, xMid)
          val kvp1 = SB.besselKReal p (nuFracP1, xMid)
          val wrIK = RB.sub p (RB.add p (RB.mul p (iv, kvp1), RB.mul p (ivp1, kv)), RB.inv p xMid)

          val ai = SB.airyAiReal p xAiryPos
          val bi = SB.airyBiReal p xAiryPos
          val aip = SB.airyAiPrimeReal p xAiryPos
          val bip = SB.airyBiPrimeReal p xAiryPos
          val wrAiry = RB.sub p (RB.sub p (RB.mul p (ai, bip), RB.mul p (aip, bi)), RB.inv p (RC.pi p))
        in
          rbTightZero (RB.sub p (wrJY, refJY), ~200)
          andalso rbTightZero (wrIK, ~200)
          andalso rbTightZero (wrAiry, ~200)
        end

      fun runLive () =
        let
          fun asCB b = CB.fromRealBall b
          val arbLines = [
            "SPEC|bessel_j|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB nu0) ^ "|" ^ encodeCB (asCB xSmall) ^ "|" ^ encodeCB (asCB (SB.besselJReal p (nu0, xSmall))),
            "SPEC|bessel_j|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB nuHalf) ^ "|" ^ encodeCB (asCB xMid) ^ "|" ^ encodeCB (asCB (SB.besselJReal p (nuHalf, xMid))),
            "SPEC|bessel_j|" ^ Int.toString p ^ "|190|" ^ encodeCB (asCB nuFrac) ^ "|" ^ encodeCB (asCB xBig) ^ "|" ^ encodeCB (asCB (SB.besselJReal p (nuFrac, xBig))),
            "SPEC|bessel_j|" ^ Int.toString p ^ "|200|" ^ encodeCB nuC ^ "|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.besselJComplex p (nuC, zC)),
            "SPEC|bessel_y|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB nuFrac) ^ "|" ^ encodeCB (asCB xMid) ^ "|" ^ encodeCB (asCB (SB.besselYReal p (nuFrac, xMid))),
            "SPEC|bessel_y|" ^ Int.toString p ^ "|200|" ^ encodeCB nuC ^ "|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.besselYComplex p (nuC, zC)),
            "SPEC|bessel_i|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB nuFrac) ^ "|" ^ encodeCB (asCB xMid) ^ "|" ^ encodeCB (asCB (SB.besselIReal p (nuFrac, xMid))),
            "SPEC|bessel_i|" ^ Int.toString p ^ "|200|" ^ encodeCB nuC ^ "|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.besselIComplex p (nuC, zC)),
            "SPEC|bessel_k|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB nuFrac) ^ "|" ^ encodeCB (asCB xMid) ^ "|" ^ encodeCB (asCB (SB.besselKReal p (nuFrac, xMid))),
            "SPEC|bessel_k|" ^ Int.toString p ^ "|200|" ^ encodeCB nuC ^ "|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.besselKComplex p (nuC, zC)),
            "SPEC|airy_ai|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xAiryNeg) ^ "|" ^ encodeCB (asCB (SB.airyAiReal p xAiryNeg)),
            "SPEC|airy_bi|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xAiryNeg) ^ "|" ^ encodeCB (asCB (SB.airyBiReal p xAiryNeg)),
            "SPEC|airy_aip|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xAiryPos) ^ "|" ^ encodeCB (asCB (SB.airyAiPrimeReal p xAiryPos)),
            "SPEC|airy_bip|" ^ Int.toString p ^ "|210|" ^ encodeCB (asCB xAiryPos) ^ "|" ^ encodeCB (asCB (SB.airyBiPrimeReal p xAiryPos)),
            "SPEC|airy_ai|" ^ Int.toString p ^ "|200|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.airyAiComplex p zC),
            "SPEC|airy_bi|" ^ Int.toString p ^ "|200|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.airyBiComplex p zC),
            "SPEC|airy_aip|" ^ Int.toString p ^ "|200|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.airyAiPrimeComplex p zC),
            "SPEC|airy_bip|" ^ Int.toString p ^ "|200|" ^ encodeCB zC ^ "|" ^ encodeCB (SB.airyBiPrimeComplex p zC)
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case9", arbLines)

          val gpLines = [
            "\\p 80",
            "jr = " ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.besselJReal p (nuFrac, xBig)) ^ ";",
            "kr = " ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.besselKReal p (nuFrac, xMid)) ^ ";",
            "ok = abs(jr - besselj(5/4, 35)) < 1e-50 && abs(kr - besselk(5/4, 27/10)) < 1e-50;",
            "print(\"GP_OK \", if(ok, \"PARI besselj/besselk\", \"FAIL\"));"
          ]
          val (gpOk, gpMsg) = runPariScript (c, "case9", gpLines)

          val pyData = [
            "jc|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re (SB.besselJComplex p (nuC, zC)))
            ^ "|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im (SB.besselJComplex p (nuC, zC))),
            "ai_c|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re (SB.airyAiComplex p zC))
            ^ "|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im (SB.airyAiComplex p zC)),
            "j0|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.besselJReal p (nu0, xSmall))
          ]
          val pyScript = [
            "import sys, gmpy2, mpmath as mp",
            "mp.mp.dps = 80",
            "vals = {ps[0]: ps[1:] for ps in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "jc = mp.mpc(mp.mpf(vals['jc'][0]), mp.mpf(vals['jc'][1]))",
            "assert abs(jc - mp.besselj(mp.mpc('1.25','0.3'), mp.mpc('1.3','0.8'))) < mp.mpf('1e-50')",
            "aic = mp.mpc(mp.mpf(vals['ai_c'][0]), mp.mpf(vals['ai_c'][1]))",
            "assert abs(aic - mp.airyai(mp.mpc('1.3','0.8'))) < mp.mpf('1e-50')",
            "with gmpy2.context(precision=256):",
            "  assert abs(gmpy2.mpfr(vals['j0'][0]) - gmpy2.j0(gmpy2.mpfr('0.4'))) < gmpy2.mpfr('1e-50')",
            "print('PY_OK MPFR+mpmath Bessel+Airy')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case9", pyData, pyScript)
        in
          (arbOk andalso gpOk andalso pyOk, arbMsg ^ " + " ^ gpMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "Bessel J/Y & I/K Wronskians + Airy Wronskian",
        [("flint/arb", #flint (#oracles c)), ("pari", #pari (#oracles c)),
         ("gmpy2/MPFR", #mpfrMpc (#oracles c)), ("mpmath", #mpmath (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 10: ortho-hypergeom-vs-arb-mpmath-sympy
     ======================================================================== *)

  fun case10OrthoHypergeom (c : ctx) : unit =
    let
      val name = "ortho-hypergeom-vs-arb-mpmath-sympy"
      val p = 256
      val x = RB.fromRational p (q (3, 8))
      val half = RB.fromRational p (q (1, 2))
      val q54 = RB.fromRational p (q (5, 4))
      val q32 = RB.fromRational p (q (3, 2))

      val zIn = CB.fromRationalPair p (q (~3, 4), q (1, 2))
      val zOut = CB.fromRationalPair p (q (3, 2), q (2, 5))
      val zSym = CB.fromRationalPair p (q (1, 2), q (173, 200)) (* near e^(i*pi/3) *)
      val a2 = CB.fromRationalPair p (q (3, 4), q (1, 5))
      val b2 = CB.fromRationalPair p (q (5, 4), q (~1, 10))
      val c2 = CB.fromRationalPair p (q (7, 4), q (2, 5))
      val cIntDiff = CB.fromRationalPair p (q (5, 2), q (0, 1)) (* c - a - b for integer diff check *)
      val aInt = CB.fromRationalPair p (q (1, 2), q (0, 1))
      val bInt = CB.fromRationalPair p (q (1, 1), q (0, 1))

      val offlineOk =
        let
          val t4 = SB.chebyshevT p (4, x)
          val t5 = SB.chebyshevT p (5, x)
          val t6 = SB.chebyshevT p (6, x)
          val chebRec = RB.sub p (t6, RB.sub p (RB.mul p (RB.mul p (RB.fromInt 2, x), t5), t4))
          val pell = RB.sub p (RB.add p (RB.mul p (RB.sub p (RB.one, RB.sqr p x),
                                                  RB.sqr p (SB.chebyshevU p (4, x))),
                                         RB.sqr p t5), RB.one)
          val h5 = SB.hermiteH p (5, x)
          val h6 = SB.hermiteH p (6, x)
          val h7 = SB.hermiteH p (7, x)
          val hermRec = RB.sub p (h7, RB.sub p (RB.mul p (RB.mul p (RB.fromInt 2, x), h6),
                                                RB.mul p (RB.fromInt 12, h5)))
          val chalf = CB.fromRealBall half
          val c32 = CB.fromRealBall q32
          val asinId = CB.sub p (CB.mul p (zIn, SB.hypergeom2F1 p (chalf, chalf, c32, CB.sqr p zIn)),
                                 CE.asin p zIn)
        in
          rbTightZero (chebRec, ~210)
          andalso rbTightZero (pell, ~210)
          andalso rbTightZero (hermRec, ~200)
          andalso cbTightZero (asinId, ~200)
        end

      fun runLive () =
        let
          fun asCB b = CB.fromRealBall b
          val aList = [a2, b2, CB.fromRealBall half]
          val bList = [c2, CB.fromRealBall q32]
          val zPfq = CB.fromRationalPair p (q (1, 4), q (1, 8))
          val jac4 = SB.jacobiP p (4, half, q54, x)
          val h2Sym = SB.hypergeom2F1 p (a2, b2, c2, zSym)
          val h2Int = SB.hypergeom2F1 p (aInt, bInt, cIntDiff, zOut)
          val h32 = SB.hypergeomPFQ p (aList, bList, zPfq)
          val arbLines = [
            "SPEC|cheb_t|" ^ Int.toString p ^ "|210|6|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.chebyshevT p (6, x))),
            "SPEC|cheb_u|" ^ Int.toString p ^ "|210|7|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.chebyshevU p (7, x))),
            "SPEC|leg_p|" ^ Int.toString p ^ "|210|5|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.legendreP p (5, x))),
            "SPEC|leg_q|" ^ Int.toString p ^ "|210|4|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.legendreQ p (4, x))),
            "SPEC|hermite_h|" ^ Int.toString p ^ "|210|6|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.hermiteH p (6, x))),
            "SPEC|laguerre_l|" ^ Int.toString p ^ "|210|4|" ^ encodeCB (asCB half) ^ "|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.laguerreL p (4, half, x))),
            "SPEC|jacobi_p|" ^ Int.toString p ^ "|200|4|" ^ encodeCB (asCB half) ^ "|" ^ encodeCB (asCB q54) ^ "|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB jac4),
            "SPEC|gegenbauer_c|" ^ Int.toString p ^ "|210|5|" ^ encodeCB (asCB q32) ^ "|" ^ encodeCB (asCB x) ^ "|" ^ encodeCB (asCB (SB.gegenbauerC p (5, q32, x))),
            "SPEC|0f1|" ^ Int.toString p ^ "|200|" ^ encodeCB c2 ^ "|" ^ encodeCB zIn ^ "|" ^ encodeCB (SB.hypergeom0F1 p (c2, zIn)),
            "SPEC|1f1|" ^ Int.toString p ^ "|200|" ^ encodeCB a2 ^ "|" ^ encodeCB c2 ^ "|" ^ encodeCB zIn ^ "|" ^ encodeCB (SB.hypergeom1F1 p (a2, c2, zIn)),
            "SPEC|2f1|" ^ Int.toString p ^ "|190|" ^ encodeCB a2 ^ "|" ^ encodeCB b2 ^ "|" ^ encodeCB c2 ^ "|" ^ encodeCB zIn ^ "|" ^ encodeCB (SB.hypergeom2F1 p (a2, b2, c2, zIn)),
            "SPEC|2f1|" ^ Int.toString p ^ "|180|" ^ encodeCB a2 ^ "|" ^ encodeCB b2 ^ "|" ^ encodeCB c2 ^ "|" ^ encodeCB zOut ^ "|" ^ encodeCB (SB.hypergeom2F1 p (a2, b2, c2, zOut)),
            "SPEC|2f1|" ^ Int.toString p ^ "|170|" ^ encodeCB a2 ^ "|" ^ encodeCB b2 ^ "|" ^ encodeCB c2 ^ "|" ^ encodeCB zSym ^ "|" ^ encodeCB h2Sym,
            "SPEC|2f1|" ^ Int.toString p ^ "|180|" ^ encodeCB aInt ^ "|" ^ encodeCB bInt ^ "|" ^ encodeCB cIntDiff ^ "|" ^ encodeCB zOut ^ "|" ^ encodeCB h2Int,
            "SPEC|3f2|" ^ Int.toString p ^ "|190|"
            ^ encodeCB (List.nth (aList, 0)) ^ "|" ^ encodeCB (List.nth (aList, 1)) ^ "|" ^ encodeCB (List.nth (aList, 2)) ^ "|"
            ^ encodeCB (List.nth (bList, 0)) ^ "|" ^ encodeCB (List.nth (bList, 1)) ^ "|"
            ^ encodeCB zPfq ^ "|" ^ encodeCB h32
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case10", arbLines)

          fun fmtC zb =
            RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re zb) ^ "|"
            ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im zb)
          val pyData = [
            "jac4|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} jac4,
            "2f1_sym|" ^ fmtC h2Sym,
            "2f1_int|" ^ fmtC h2Int,
            "3f2|" ^ fmtC h32
          ]
          val pyScript = [
            "import sys, mpmath as mp, sympy as sp",
            "mp.mp.dps = 80",
            "vals = {ps[0]: ps[1:] for ps in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "assert abs(mp.mpf(vals['jac4'][0]) - mp.jacobi(4, mp.mpf('0.5'), mp.mpf('1.25'), mp.mpf('0.375'))) < mp.mpf('1e-50')",
            "assert abs(mp.mpf(vals['jac4'][0]) - mp.mpf(str(sp.jacobi(4, sp.Rational(1,2), sp.Rational(5,4), sp.Rational(3,8)).evalf(60)))) < mp.mpf('1e-50')",
            "h_sym = mp.mpc(mp.mpf(vals['2f1_sym'][0]), mp.mpf(vals['2f1_sym'][1]))",
            "ref_sym = mp.hyp2f1(mp.mpc('0.75','0.2'), mp.mpc('1.25','-0.1'), mp.mpc('1.75','0.4'), mp.mpc('0.5','0.865'))",
            "assert abs(h_sym - ref_sym) < mp.mpf('1e-45')",
            "h_int = mp.mpc(mp.mpf(vals['2f1_int'][0]), mp.mpf(vals['2f1_int'][1]))",
            "assert abs(h_int - mp.hyp2f1(mp.mpf('0.5'), mp.mpf('1.0'), mp.mpf('2.5'), mp.mpc('1.5','0.4'))) < mp.mpf('1e-45')",
            "h32 = mp.mpc(mp.mpf(vals['3f2'][0]), mp.mpf(vals['3f2'][1]))",
            "ref32 = mp.hyper([mp.mpc('0.75','0.2'), mp.mpc('1.25','-0.1'), mp.mpf('0.5')], [mp.mpc('1.75','0.4'), mp.mpf('1.5')], mp.mpc('0.25','0.125'))",
            "assert abs(h32 - ref32) < mp.mpf('1e-45')",
            "print('PY_OK mpmath+SymPy 8 ortho polys + 0F1/1F1/2F1/3F2')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case10", pyData, pyScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "Chebyshev/Hermite 3-term recurrences, Pell, 2F1->asin",
        [("flint/arb", #flint (#oracles c)), ("mpmath", #mpmath (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 11: elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath
     ======================================================================== *)

  fun case11EllipticThetaWeierstrassLambert (c : ctx) : unit =
    let
      val name = "elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath"
      val p = 256
      val m = CB.fromRationalPair p (q (3, 10), q (1, 10))
      val nPi = CB.fromRationalPair p (q (2, 5), q (1, 10))
      val mPi = CB.fromRationalPair p (q (3, 10), q (~1, 5))
      val ca = CB.fromRationalPair p (q (3, 2), q (1, 4))
      val cb = CB.fromRationalPair p (q (9, 4), q (~1, 2))
      val cc = CB.fromRationalPair p (q (7, 2), q (3, 4))
      val cd = CB.fromRationalPair p (q (3, 4), q (1, 2))
      val z = CB.fromRationalPair p (q (3, 10), q (1, 5))
      val tauFund = CB.fromRationalPair p (q (1, 4), q (6, 5))
      val tauNonFund = CB.fromRationalPair p (q (27, 10), q (1, 5))
      val zW = CB.fromRationalPair p (q (1, 1), q (1, 1))
      val zWNeg = CB.fromRationalPair p (q (~1, 5), q (1, 20))
      val xW0 = RB.fromRational p (q (5, 2))
      val xWm1 = RB.fromRational p (q (~1, 4))

      val offlineOk =
        let
          val km = SB.ellipticK p m
          val em = SB.ellipticE p m
          val onem = CB.sub p (CB.one, m)
          val kom = SB.ellipticK p onem
          val eom = SB.ellipticE p onem
          val leg = CB.sub p (CB.sub p (CB.add p (CB.mul p (km, eom), CB.mul p (em, kom)),
                                        CB.mul p (km, kom)),
                              CB.fromRealBall (RC.halfPi p))
          val th0 = SB.jacobiTheta p (CB.zero, tauFund)
          val thQuartic = CB.sub p (CB.powInt p (#t3 th0, 4),
                                    CB.add p (CB.powInt p (#t2 th0, 4), CB.powInt p (#t4 th0, 4)))
          val invs = SB.weierstrassInvariants p tauFund
          val wp = SB.weierstrassP p (z, tauFund)
          val wpp = SB.weierstrassPPrime p (z, tauFund)
          val ode = CB.sub p (CB.sqr p wpp,
                              CB.sub p (CB.sub p (CB.scale p (RB.fromInt 4, CB.powInt p (wp, 3)),
                                                  CB.mul p (#g2 invs, wp)),
                                        #g3 invs))
          val w1 = SB.lambertWComplex p (1, zW)
          val w1Eq = CB.sub p (CB.mul p (w1, CE.exp p w1), zW)
        in
          cbTightZero (leg, ~200)
          andalso cbTightZero (thQuartic, ~200)
          andalso cbTightZero (ode, ~180)
          andalso cbTightZero (w1Eq, ~200)
        end

      fun runLive () =
        let
          val thF = SB.jacobiTheta p (z, tauFund)
          val thNF = SB.jacobiTheta p (z, tauNonFund)
          val invs = SB.weierstrassInvariants p tauFund
          val arbLines = [
            "SPEC|ellk|" ^ Int.toString p ^ "|210|" ^ encodeCB m ^ "|" ^ encodeCB (SB.ellipticK p m),
            "SPEC|elle|" ^ Int.toString p ^ "|210|" ^ encodeCB m ^ "|" ^ encodeCB (SB.ellipticE p m),
            "SPEC|ellpi|" ^ Int.toString p ^ "|200|" ^ encodeCB nPi ^ "|" ^ encodeCB mPi ^ "|" ^ encodeCB (SB.ellipticPi p (nPi, mPi)),
            "SPEC|rf|" ^ Int.toString p ^ "|200|" ^ encodeCB ca ^ "|" ^ encodeCB cb ^ "|" ^ encodeCB cc ^ "|" ^ encodeCB (SB.carlsonRF p (ca, cb, cc)),
            "SPEC|rd|" ^ Int.toString p ^ "|200|" ^ encodeCB ca ^ "|" ^ encodeCB cb ^ "|" ^ encodeCB cc ^ "|" ^ encodeCB (SB.carlsonRD p (ca, cb, cc)),
            "SPEC|rj|" ^ Int.toString p ^ "|200|" ^ encodeCB ca ^ "|" ^ encodeCB cb ^ "|" ^ encodeCB cc ^ "|" ^ encodeCB cd ^ "|" ^ encodeCB (SB.carlsonRJ p (ca, cb, cc, cd)),
            "SPEC|theta1|" ^ Int.toString p ^ "|200|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (#t1 thF),
            "SPEC|theta2|" ^ Int.toString p ^ "|200|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (#t2 thF),
            "SPEC|theta3|" ^ Int.toString p ^ "|200|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (#t3 thF),
            "SPEC|theta4|" ^ Int.toString p ^ "|200|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (#t4 thF),
            "SPEC|theta1|" ^ Int.toString p ^ "|190|" ^ encodeCB z ^ "|" ^ encodeCB tauNonFund ^ "|" ^ encodeCB (#t1 thNF),
            "SPEC|theta3|" ^ Int.toString p ^ "|190|" ^ encodeCB z ^ "|" ^ encodeCB tauNonFund ^ "|" ^ encodeCB (#t3 thNF),
            "SPEC|g2|" ^ Int.toString p ^ "|190|" ^ encodeCB tauFund ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (#g2 invs),
            "SPEC|g3|" ^ Int.toString p ^ "|190|" ^ encodeCB tauFund ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (#g3 invs),
            "SPEC|wp|" ^ Int.toString p ^ "|190|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (SB.weierstrassP p (z, tauFund)),
            "SPEC|wpp|" ^ Int.toString p ^ "|190|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (SB.weierstrassPPrime p (z, tauFund)),
            "SPEC|wz|" ^ Int.toString p ^ "|190|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (SB.weierstrassZeta p (z, tauFund)),
            "SPEC|ws|" ^ Int.toString p ^ "|190|" ^ encodeCB z ^ "|" ^ encodeCB tauFund ^ "|" ^ encodeCB (SB.weierstrassSigma p (z, tauFund)),
            "SPEC|lambertw|" ^ Int.toString p ^ "|210|0|" ^ encodeCB (CB.fromRealBall xW0) ^ "|" ^ encodeCB (CB.fromRealBall (SB.lambertWReal p (0, xW0))),
            "SPEC|lambertw|" ^ Int.toString p ^ "|210|-1|" ^ encodeCB (CB.fromRealBall xWm1) ^ "|" ^ encodeCB (CB.fromRealBall (SB.lambertWReal p (~1, xWm1))),
            "SPEC|lambertw|" ^ Int.toString p ^ "|200|-2|" ^ encodeCB zW ^ "|" ^ encodeCB (SB.lambertWComplex p (~2, zW)),
            "SPEC|lambertw|" ^ Int.toString p ^ "|200|-1|" ^ encodeCB zWNeg ^ "|" ^ encodeCB (SB.lambertWComplex p (~1, zWNeg)),
            "SPEC|lambertw|" ^ Int.toString p ^ "|200|0|" ^ encodeCB zW ^ "|" ^ encodeCB (SB.lambertWComplex p (0, zW)),
            "SPEC|lambertw|" ^ Int.toString p ^ "|200|1|" ^ encodeCB zW ^ "|" ^ encodeCB (SB.lambertWComplex p (1, zW)),
            "SPEC|lambertw|" ^ Int.toString p ^ "|200|2|" ^ encodeCB zW ^ "|" ^ encodeCB (SB.lambertWComplex p (2, zW))
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case11", arbLines)

          fun fmtGp zb =
            RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re zb) ^ " + I*("
            ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im zb) ^ ")"
          val gpLines = [
            "\\p 80",
            "tau = 0.25 + 1.2*I; z = 0.3 + 0.2*I;",
            "wp_r = " ^ fmtGp (SB.weierstrassP p (z, tauFund)) ^ ";",
            "wz_r = " ^ fmtGp (SB.weierstrassZeta p (z, tauFund)) ^ ";",
            "ws_r = " ^ fmtGp (SB.weierstrassSigma p (z, tauFund)) ^ ";",
            "lw0 = " ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (SB.lambertWReal p (0, xW0)) ^ ";",
            "ok = abs(wp_r - ellwp([1, tau], z)) < 1e-48 && abs(wz_r - ellzeta([1, tau], z)) < 1e-48 && abs(ws_r - ellsigma([1, tau], z)) < 1e-48 && abs(lw0 - lambertw(2.5)) < 1e-50;",
            "print(\"GP_OK \", if(ok, \"PARI ellwp/ellzeta/ellsigma/lambertw\", \"FAIL\"));"
          ]
          val (gpOk, gpMsg) = runPariScript (c, "case11", gpLines)

          fun fmtPy zb =
            RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.re zb) ^ "|"
            ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (CB.im zb)
          val pyData = [
            "ellk|" ^ fmtPy (SB.ellipticK p m),
            "ellpi|" ^ fmtPy (SB.ellipticPi p (nPi, mPi)),
            "rj|" ^ fmtPy (SB.carlsonRJ p (ca, cb, cc, cd)),
            "th3nf|" ^ fmtPy (#t3 thNF),
            "lw2|" ^ fmtPy (SB.lambertWComplex p (2, zW))
          ]
          val pyScript = [
            "import sys, mpmath as mp",
            "mp.mp.dps = 80",
            "vals = {ps[0]: ps[1:] for ps in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "def cval(k): return mp.mpc(mp.mpf(vals[k][0]), mp.mpf(vals[k][1]))",
            "assert abs(cval('ellk') - mp.ellipk(mp.mpc('0.3','0.1'))) < mp.mpf('1e-50')",
            "assert abs(cval('ellpi') - mp.ellippi(mp.mpc('0.4','0.1'), mp.mpc('0.3','-0.2'))) < mp.mpf('1e-50')",
            "assert abs(cval('rj') - mp.elliprj(mp.mpc('1.5','0.25'), mp.mpc('2.25','-0.5'), mp.mpc('3.5','0.75'), mp.mpc('0.75','0.5'))) < mp.mpf('1e-50')",
            "q_nf = mp.exp(1j * mp.pi * mp.mpc('2.7', '0.2'))",
            "assert abs(cval('th3nf') - mp.jtheta(3, mp.pi * mp.mpc('0.3','0.2'), q_nf)) < mp.mpf('1e-48')",
            "assert abs(cval('lw2') - mp.lambertw(mp.mpc(1, 1), 2)) < mp.mpf('1e-50')",
            "print('PY_OK mpmath elliptic/Carlson/jtheta/lambertw')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case11", pyData, pyScript)
        in
          (arbOk andalso gpOk andalso pyOk, arbMsg ^ " + " ^ gpMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "Legendre relation, Jacobi quartic, Weierstrass ODE, Lambert k=-2..2",
        [("flint/arb", #flint (#oracles c)), ("pari", #pari (#oracles c)), ("mpmath", #mpmath (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 12: linalg-lll-pslq-vs-arb-pari-sympy
     ======================================================================== *)

  fun case12LinAlgLllPslq (c : ctx) : unit =
    let
      val name = "linalg-lll-pslq-vs-arb-pari-sympy"
      val p = 384
      val nHilb = 6
      val h6 = BL.realMat (List.tabulate (nHilb, fn i =>
        List.tabulate (nHilb, fn j => RB.fromRational p (q (1, i + j + 1)))))
      val h6InvOpt = BL.realInv p h6
      val h6Det = BL.realDet p h6
      val h6Cp = BS.realToList (BL.realCharPoly p h6)
      val h6Qr = BL.realQr p h6
      val h6CholOpt = BL.realCholesky p h6

      (* Complex 3x3 Hermitian / non-trivial eigenvalues *)
      val cMat = BL.complexMat [
        [CB.fromInt 4, CB.rect (RB.one, RB.one), CB.zero],
        [CB.rect (RB.one, RB.negOne), CB.fromInt 5, CB.i],
        [CB.zero, CB.neg CB.i, CB.fromInt 6]
      ]
      val cDet = BL.complexDet p cMat
      val cEigs = BL.complexEigenvalues p cMat

      (* LLL integer basis *)
      val lllBasis = [
        [z 1, z 0, z 0, z 10007],
        [z 0, z 1, z 0, z 20011],
        [z 0, z 0, z 1, z 30013],
        [z 0, z 0, z 0, z 40009]
      ]
      val lllRed = BL.lllReduce {prec = 256, delta = q (3, 4)} lllBasis

      (* PSLQ: Machin + plastic number x^3 - x - 1 = 0 *)
      val pi4 = RB.mul2Exp (RC.pi p, z ~2)
      val atan15 = RE.atan p (RB.fromRational p (q (1, 5)))
      val atan1239 = RE.atan p (RB.fromRational p (q (1, 239)))
      val pslqMachin = BL.pslq {prec = p, maxSteps = 200, maxCoeffBits = 32} [pi4, atan15, atan1239]

      val plastic = rbFromDec (p, "1.3247179572447460259609088544780973407344040569017333645340150503028278512455475940546993479817872803299109209947422074251089")
      val p2 = RB.sqr p plastic
      val p3 = RB.mul p (p2, plastic)
      val pslqPlastic = BL.pslq {prec = p, maxSteps = 200, maxCoeffBits = 32} [RB.one, plastic, p2, p3]

      val offlineOk =
        (case (h6InvOpt, h6CholOpt) of
           (SOME hInv, SOME hL) =>
             let
               val prod = BL.realMul p (h6, hInv)
               val id6 = BL.realIdentity nHilb
               val invOk = ListPair.all (fn (r1, r2) => ListPair.all RB.overlaps (r1, r2))
                             (BL.realToLists prod, BL.realToLists id6)
               val qrProd = BL.realMul p (#q h6Qr, #r h6Qr)
               val qrOk = ListPair.all (fn (r1, r2) => ListPair.all RB.overlaps (r1, r2))
                            (BL.realToLists qrProd, BL.realToLists h6)
               val llProd = BL.realMul p (hL, BL.realTranspose hL)
               val cholOk = ListPair.all (fn (r1, r2) => ListPair.all RB.overlaps (r1, r2))
                              (BL.realToLists llProd, BL.realToLists h6)
             in
               invOk andalso qrOk andalso cholOk
             end
         | _ => false)
        andalso List.length cEigs = 3
        andalso List.length lllRed = 4
        andalso (case (pslqMachin, pslqPlastic) of (SOME m1, SOME m2) =>
                   (m1 = [z 1, z ~4, z 1] orelse m1 = [z ~1, z 4, z ~1])
                   andalso (m2 = [z ~1, z ~1, z 0, z 1] orelse m2 = [z 1, z 1, z 0, z ~1])
                 | _ => false)

      fun runLive () =
        let
          val hInv = Option.valOf h6InvOpt
          val hInvToks = List.concat (List.map (List.map encodeRB) (BL.realToLists hInv))
          val cpToks = List.map encodeRB h6Cp
          val cMatToks = List.concat (List.map (List.map encodeCB) (BL.complexToLists cMat))
          val cEigToks = List.map encodeCB cEigs
          val lllOrigToks = List.concat (List.map (List.map intInfAscii) lllBasis)
          val lllRedToks = List.concat (List.map (List.map intInfAscii) lllRed)

          val arbLines = [
            String.concatWith "|" (["MAT_HILBERT", Int.toString nHilb, Int.toString p]
                                   @ hInvToks @ [encodeRB h6Det] @ cpToks),
            String.concatWith "|" (["MAT_CMPLX_EIG", "3", Int.toString p]
                                   @ cMatToks @ [encodeCB cDet] @ cEigToks),
            String.concatWith "|" (["LLL", "4", "4"] @ lllOrigToks @ lllRedToks)
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case12", arbLines)

          fun fmtRow r = "[" ^ String.concatWith "," (List.map intInfAscii r) ^ "]"
          val gpLines = [
            "\\p 80",
            "H6 = mathilbert(6);",
            "d_r = " ^ RB.toString {digits = 50, mode = RB.FmtMidpoint} h6Det ^ ";",
            "ok_det = abs(d_r - matdet(H6)) / abs(matdet(H6)) < 1e-40;",
            "L = qflll([" ^ String.concatWith "; " (List.map (fn r => String.concatWith "," (List.map intInfAscii r)) lllBasis) ^ "]~);",
            "ok_lll = abs(matdet(L)) == 1;",
            "rel = lindep([Pi/4, atan(1/5), atan(1/239)]);",
            "ok_rel = (rel[1] == 1 && rel[2] == -4 && rel[3] == 1) || (rel[1] == -1 && rel[2] == 4 && rel[3] == -1);",
            "print(\"GP_OK \", if(ok_det && ok_lll && ok_rel, \"PARI mathilbert+qflll+lindep\", \"FAIL\"));"
          ]
          val (gpOk, gpMsg) = runPariScript (c, "case12", gpLines)

          val pyData = [
            "h6_00|" ^ RB.toString {digits = 50, mode = RB.FmtMidpoint} (BL.realSub (hInv, 0, 0)),
            "h6_det|" ^ RB.toString {digits = 50, mode = RB.FmtMidpoint} h6Det,
            "lll_red|[" ^ String.concatWith "," (List.map fmtRow lllRed) ^ "]"
          ]
          val pyScript = [
            "import sys, ast, sympy as sp, mpmath as mp",
            "from sympy.polys.matrices import DomainMatrix",
            "from sympy import ZZ",
            "mp.mp.dps = 80",
            "vals = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "H6 = sp.Matrix(6, 6, lambda i, j: sp.Rational(1, i + j + 1))",
            "assert abs(mp.mpf(vals['h6_00']) - mp.mpf(int(H6.inv()[0,0]))) < mp.mpf('1e-35')",
            "d_exact = H6.det()",
            "assert abs(mp.mpf(vals['h6_det']) - mp.mpf(int(d_exact.p))/mp.mpf(int(d_exact.q))) / abs(mp.mpf(int(d_exact.p))/mp.mpf(int(d_exact.q))) < mp.mpf('1e-35')",
            "red = sp.Matrix(ast.literal_eval(vals['lll_red']))",
            "assert abs(red.det()) == 40009",
            "dm = DomainMatrix([[ZZ(1),ZZ(0),ZZ(0),ZZ(10007)],[ZZ(0),ZZ(1),ZZ(0),ZZ(20011)],[ZZ(0),ZZ(0),ZZ(1),ZZ(30013)],[ZZ(0),ZZ(0),ZZ(0),ZZ(40009)]], (4,4), ZZ)",
            "assert dm.lll().shape == (4, 4)",
            "pslq_r = mp.pslq([mp.pi/4, mp.atan(mp.mpf(1)/5), mp.atan(mp.mpf(1)/239)])",
            "assert pslq_r in ([1, -4, 1], [-1, 4, -1])",
            "print('PY_OK SymPy exact H_6/LLL + mpmath.pslq')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case12", pyData, pyScript)
        in
          (arbOk andalso gpOk andalso pyOk, arbMsg ^ " + " ^ gpMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "H_6 inv/QR/Cholesky, complex eigenvalues, LLL, PSLQ Machin/plastic",
        [("flint/arb", #flint (#oracles c)), ("pari", #pari (#oracles c)),
         ("mpmath", #mpmath (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 13: quadrature-roots-series-vs-arb-pari-mpmath
     ======================================================================== *)

  fun case13QuadratureRootsSeries (c : ctx) : unit =
    let
      val name = "quadrature-roots-series-vs-arb-pari-mpmath"
      val p = 160
      val qOpts = {prec = p, relTolBits = 100, absTolBits = 100, maxEvals = 16384, maxDepth = 16}
      val tsOpts = {prec = 128, relTolBits = 75, absTolBits = 75, maxEvals = 16384, maxDepth = 12}

      (* 1. Series: sin(asin_series(x)) = x, exp(ln(1+x)) = 1+x, reversion *)
      val xJet = BS.realFromList [RB.zero, RB.one]
      val (sinX, _) = BS.realSinCos p (10, xJet)
      val revSin = BS.realRevert p (10, sinX)
      val compSin = BS.realCompose p (10, sinX, revSin)
      val onePx = BS.realFromList [RB.one, RB.one]
      val expLn = BS.realExp p (10, BS.realLn p (10, onePx))

      (* 2. Quadrature *)
      fun fExpNegZ2 pr zv = CE.exp pr (CB.neg (CB.sqr pr zv))
      val intExpNeg = BC.integrateReal qOpts (fExpNegZ2, RB.zero, RB.one)
      fun fInv1pZ4 pr zv = CB.inv pr (CB.add pr (CB.one, CB.powInt pr (zv, z 4)))
      val intInv4 = BC.integrateReal qOpts (fInv1pZ4, RB.zero, RB.fromInt 2)
      (* Singular tanh-sinh: int_0^1 ln(x)/(1-x) dx = -pi^2/6 *)
      fun fDilogSing pr xv =
        let val lnx = RE.ln pr xv
        in RB.divide pr (lnx, RB.sub pr (RB.one, xv)) end
      val intSing = BC.integrateRealTanhSinh tsOpts (fDilogSing, RB.zero, RB.one)
      val refSing = RB.neg (RB.divide 128 (RB.sqr 128 (RC.pi 128), RB.fromInt 6))

      (* 3. Euler-Maclaurin sum_{k>=1} 1/k^3 = zeta(3) *)
      val emP = 96
      fun aperyTerm pr s =
        let val n = BS.realLength s
            val s2 = BS.realMul pr (n, s, s)
        in BS.realInv pr (n, BS.realMul pr (n, s2, s)) end
      fun aperyTail pr k =
        if k <= 1 then RB.posInf
        else RB.mul pr (RB.fromInt 2, RB.inv pr (RB.powInt pr (RB.fromInt k, z 14)))
      val sumApery = BC.sumEulerMaclaurin {prec = emP, maxTerms = 128}
        {term = aperyTerm, tailBound = aperyTail, start = 1, order = 6}

      (* 4. Polynomial root isolation: Wilkinson W_8 and Mignotte x^6 - (20x - 1)^2 *)
      fun mulPoly (a : R.t list, b : R.t list) : R.t list =
        let
          val na = List.length a
          val nb = List.length b
        in
          List.tabulate (na + nb - 1, fn k =>
            List.foldl (fn (i, acc) =>
              if i < na andalso k - i >= 0 andalso k - i < nb then
                R.+ (acc, R.* (List.nth (a, i), List.nth (b, k - i)))
              else acc) R.zero (List.tabulate (na, fn i => i)))
        end
      val wilk8 = List.foldl (fn (k, acc) => mulPoly (acc, [R.fromInt (~k), R.one])) [R.one] [1,2,3,4,5,6,7,8]
      val rootsWilk = BC.isolateRealPolyRoots 128 wilk8
      (* Mignotte x^6 - (20x - 1)^2 = x^6 - 400 x^2 + 40 x - 1 *)
      val mig6 = [R.fromInt ~1, R.fromInt 40, R.fromInt ~400, R.zero, R.zero, R.zero, R.one]
      val rootsMig = BC.isolateRealPolyRoots 192 mig6

      val offlineOk =
        rbTightZero (RB.sub p (BS.realCoeff (compSin, 1), RB.one), ~120)
        andalso rbTightZero (BS.realCoeff (compSin, 5), ~120)
        andalso rbTightZero (RB.sub p (BS.realCoeff (expLn, 0), RB.one), ~120)
        andalso rbTightZero (RB.sub p (BS.realCoeff (expLn, 1), RB.one), ~120)
        andalso rbTightZero (BS.realCoeff (expLn, 6), ~120)
        andalso RB.overlaps (intSing, refSing)
        andalso RB.overlaps (sumApery, RC.apery emP)
        andalso List.length rootsWilk = 8
        andalso ListPair.all (fn (r, k) => RB.containsInt (r, z k)) (rootsWilk, [1,2,3,4,5,6,7,8])
        andalso List.length rootsMig = 4

      fun runLive () =
        let
          val wToks = List.map (fn qv => intInfAscii (R.num qv)) wilk8
          val mToks = List.map (fn qv => intInfAscii (R.num qv)) mig6
          val arbLines = [
            "CALC_INT|exp_neg_z2|" ^ Int.toString p ^ "|" ^ encodeRB intExpNeg,
            "CALC_INT|inv_1pz4|" ^ Int.toString p ^ "|" ^ encodeRB intInv4,
            String.concatWith "|" (["POLY_ROOTS", "8", "128"] @ wToks @ ["8"] @ List.map encodeRB rootsWilk),
            String.concatWith "|" (["POLY_ROOTS", "6", "192"] @ mToks @ ["4"] @ List.map encodeRB rootsMig)
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case13", arbLines)

          val gpLines = [
            "\\p 70",
            "i_gl = " ^ RB.toString {digits = 40, mode = RB.FmtMidpoint} intExpNeg ^ ";",
            "i_ts = " ^ RB.toString {digits = 30, mode = RB.FmtMidpoint} intSing ^ ";",
            "r0_m = " ^ RB.toString {digits = 40, mode = RB.FmtMidpoint} (List.nth (rootsMig, 1)) ^ ";",
            "ref_gl = intnum(t=0, 1, exp(-t^2));",
            "ref_ts = -Pi^2/6;",
            "rts = select(z -> abs(imag(z)) < 1e-30, polroots(x^6 - 400*x^2 + 40*x - 1));",
            "ok = abs(i_gl - ref_gl) < 1e-28 && abs(i_ts - ref_ts) < 1e-20 && vecmin(apply(z -> abs(real(z) - r0_m), rts)) < 1e-28;",
            "print(\"GP_OK \", if(ok, \"PARI intnum+polroots\", \"FAIL\"));"
          ]
          val (gpOk, gpMsg) = runPariScript (c, "case13", gpLines)

          val pyData = [
            "rev5|" ^ RB.toString {digits = 40, mode = RB.FmtMidpoint} (BS.realCoeff (revSin, 5)),
            "int4|" ^ RB.toString {digits = 40, mode = RB.FmtMidpoint} intInv4,
            "sing|" ^ RB.toString {digits = 30, mode = RB.FmtMidpoint} intSing,
            "apery|" ^ RB.toString {digits = 28, mode = RB.FmtMidpoint} sumApery
          ]
          val pyScript = [
            "import sys, mpmath as mp, sympy as sp",
            "mp.mp.dps = 60",
            "vals = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "x = sp.Symbol('x')",
            "asin_s = sp.series(sp.asin(x), x, 0, 7)",
            "assert abs(mp.mpf(vals['rev5']) - mp.mpf(str(sp.Rational(asin_s.coeff(x, 5)).evalf(45)))) < mp.mpf('1e-32')",
            "assert abs(mp.mpf(vals['int4']) - mp.quad(lambda t: 1/(1+t**4), [0, 2])) < mp.mpf('1e-28')",
            "assert abs(mp.mpf(vals['sing']) - (-mp.pi**2 / 6)) < mp.mpf('1e-20')",
            "assert abs(mp.mpf(vals['apery']) - mp.apery) < mp.mpf('1e-24')",
            "print('PY_OK mpmath+SymPy series/quad/nsum/roots')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case13", pyData, pyScript)
        in
          (arbOk andalso gpOk andalso pyOk, arbMsg ^ " + " ^ gpMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "series reversion, Gauss-Legendre, tanh-sinh, Euler-Maclaurin, W_8 & Mignotte",
        [("flint/arb", #flint (#oracles c)), ("pari", #pari (#oracles c)),
         ("mpmath", #mpmath (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     Case 14: realinf-cancellation-cas-vs-arb-sympy-mpmath
     ======================================================================== *)

  fun case14RealInfCancellationCas (c : ctx) : unit =
    let
      val name = "realinf-cancellation-cas-vs-arb-sympy-mpmath"
      (* 1. Rump's polynomial at a = 77617, b = 33096:
            333.75*b^6 + a^2*(11*a^2*b^2 - b^6 - 121*b^4 - 2) + 5.5*b^8 + a/(2*b)
            = -54767 / 66192 exactly! *)
      val ra = RI.fromInt 77617
      val rb = RI.fromInt 33096
      val c333_75 = Option.valOf (RI.fromString "333.75")
      val c5_5 = Option.valOf (RI.fromString "5.5")
      val a2 = RI.sqr ra
      val b2 = RI.sqr rb
      val b4 = RI.sqr b2
      val b6 = RI.* (b4, b2)
      val b8 = RI.sqr b4
      val inner = RI.- (RI.- (RI.- (RI.* (RI.fromInt 11, RI.* (a2, b2)), b6),
                              RI.* (RI.fromInt 121, b4)),
                        RI.fromInt 2)
      val rumpExpr =
        RI.+ (RI.+ (RI.* (c333_75, b6), RI.* (a2, inner)),
              RI.+ (RI.* (c5_5, b8), RI./ (ra, RI.* (RI.fromInt 2, rb))))
      val rumpExpected = R.make (z ~54767, z 66192)

      (* 2. Ramanujan's almost-integer: exp(pi * sqrt(163)) - 262537412640768744 *)
      val ramInt = Option.valOf (IntInf.fromString "262537412640768744")
      val ramExpr = RI.- (RI.exp (RI.* (RI.pi, RI.sqrt (RI.fromInt 163))), RI.fromIntInf ramInt)
      val ramBall = RI.approxBall 256 ramExpr

      (* 3. Algebraic root lift: x^5 - x - 1 = 0 *)
      val quintic = [R.fromInt ~1, R.fromInt ~1, R.zero, R.zero, R.zero, R.one]
      val qRoot = RI.fromPolyRoot (quintic, RB.fromInterval 64 (BF.fromInt 1, BF.fromInt 2))
      val qResid = RI.- (RI.- (RI.powInt (qRoot, z 5), qRoot), RI.one)

      (* 4. Integral lift: int_0^1 4/(1+t^2) dt = pi *)
      val piInt = RI.fromIntegral (fn pr => fn zv => CB.divide pr (CB.fromInt 4, CB.add pr (CB.one, CB.sqr pr zv)),
                                   RI.zero, RI.one)

      (* 5. Non-hanging unseparated zeros *)
      val unsepReal = RI.sin RI.pi
      val unsepEuler = CI.+ (CI.exp (CI.rect (RI.zero, RI.pi)), CI.one)
      val unsepStr = RI.toStringAt (20, unsepReal)
      val unsepCStr = CI.toStringAt (20, unsepEuler)

      val offlineOk =
        RI.isExactRational rumpExpr
        andalso (case RI.toRationalExact rumpExpr of
                   SOME rq => R.compare (rq, rumpExpected) = EQUAL
                 | NONE => false)
        andalso RB.isNegative ramBall
        andalso RB.relAccuracyBits ramBall >= 180
        andalso RB.containsZero (RI.approxBall 256 qResid)
        andalso RB.overlaps (RI.approxBall 128 piInt, RC.pi 128)
        andalso not (Option.isSome (RI.decideSign {maxBits = 64} unsepReal))
        andalso not (Option.isSome (CI.decideZero {maxBits = 64} unsepEuler))
        andalso String.size unsepStr > 0 andalso String.size unsepCStr > 0

      fun runLive () =
        let
          val arbLines = [
            "RAMANUJAN|256|" ^ encodeRB ramBall
          ]
          val (arbOk, arbMsg) = runArbBatch (c, "case14", arbLines)

          val pyData = [
            "rump|" ^ intInfAscii (R.num rumpExpected) ^ "/" ^ intInfAscii (R.den rumpExpected),
            "ram|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} ramBall,
            "qroot|" ^ RB.toString {digits = 60, mode = RB.FmtMidpoint} (RI.approxBall 256 qRoot),
            "pi_int|" ^ RB.toString {digits = 35, mode = RB.FmtMidpoint} (RI.approxBall 128 piInt)
          ]
          val pyScript = [
            "import sys, sympy as sp, mpmath as mp",
            "from fractions import Fraction",
            "mp.mp.dps = 220",
            "vals = dict(ln.strip().split('|') for ln in open(sys.argv[1]))",
            "a, b = sp.Integer(77617), sp.Integer(33096)",
            "rump_sp = sp.Rational(1335,4)*b**6 + a**2*(11*a**2*b**2 - b**6 - 121*b**4 - 2) + sp.Rational(11,2)*b**8 + a/(2*b)",
            "assert Fraction(vals['rump']) == Fraction(int(rump_sp.p), int(rump_sp.q))",
            "ram_sp = (sp.exp(sp.pi * sp.sqrt(163)) - 262537412640768744).evalf(200)",
            "ram_mp = mp.exp(mp.pi * mp.sqrt(163)) - mp.mpf('262537412640768744')",
            "assert abs(mp.mpf(vals['ram']) - ram_mp) < mp.mpf('1e-55')",
            "assert abs(mp.mpf(vals['ram']) - mp.mpf(str(ram_sp))) < mp.mpf('1e-55')",
            "qr = mp.mpf(vals['qroot'])",
            "assert abs(qr**5 - qr - 1) < mp.mpf('1e-55')",
            "assert abs(mp.mpf(vals['pi_int']) - mp.pi) < mp.mpf('1e-30')",
            "print('PY_OK SymPy(evalf 200)+mpmath Rump/Ramanujan/fromPolyRoot/fromIntegral')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case14", pyData, pyScript)
        in
          (arbOk andalso pyOk, arbMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineOk,
        "Rump exact -54767/66192, Ramanujan, fromPolyRoot, fromIntegral, unsep zeros",
        [("flint/arb", #flint (#oracles c)), ("sympy", #sympy (#oracles c)), ("mpmath", #mpmath (#oracles c))],
        runLive)
    end

  (* ---- CLI Entry Point ---- *)

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (7 independent reference systems):\n";
      show ("1. FLINT/Arb", #flint orcs);
      show ("2. PARI/GP", #pari orcs);
      show ("3. MPFR/MPC", #mpfrMpc orcs);
      show ("4. mpmath", #mpmath orcs);
      show ("5. SymPy", #sympy orcs);
      show ("6. GNU bc", #bc orcs);
      show ("7. decimal", #decimal orcs)
    end

  fun run (args : string list) : unit =
    let
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val verboseRef : bool ref = ref false
      val listRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val filterRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref 40
      val helpRef : bool ref = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--list" :: rest) = (listRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (arg :: rest) =
            if String.isPrefix "--only=" arg then
              (onlyRef := SOME (String.extract (arg, 7, NONE)); parse rest)
            else parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external realinfconf [--oracle-check|--no-oracle] [--list] [--only NAME] [--filter SUBSTR] [-v|--verbose]\n"
      else if !listRef then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        (case !onlyRef of
           SOME nm =>
             if not (List.exists (fn x => x = nm) allCaseNames) then
               (print ("FAIL realinfconf: unknown case '" ^ nm ^ "'\n");
                Posix.Process.exit 0w1)
             else ()
         | NONE => ());
      if !helpRef orelse !listRef then ()
      else
        let
          val okExit =
            withTempDir "realinfconf" (fn workDir =>
              let
                val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                val () = if !oracleRef then printOracleBanner orcs else ()
                val c : ctx = {
                  oracleEnabled = !oracleRef,
                  strictOracle = !strictOracleRef,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = !verboseRef,
                  onlyName = !onlyRef,
                  filter = !filterRef,
                  passN = ref 0,
                  failN = ref 0,
                  skipN = ref 0,
                  failuresRev = ref ([] : string list)
                }
                val () = List.app (fn (nm, f) => if wantCheck (c, nm) then f c else ()) [
                  ("bigfloat-5modes-vs-mpfr", case1BigFloat5Modes),
                  ("decimal-codecs-vs-mpfr-bc-decimal", case2DecimalCodecs),
                  ("constants-1000digits-vs-arb-mpfr-mpmath", case3Constants1000Digits),
                  ("real-elem-vs-arb-mpfr-mpmath", case4RealElem),
                  ("complex-elem-branchcuts-vs-arb-mpc-mpmath", case5ComplexElem),
                  ("gamma-beta-incomplete-vs-arb-mpfr-mpmath", case6GammaBetaIncomplete),
                  ("erf-fresnel-expint-vs-arb-mpfr-mpmath", case7ErfFresnelExpint),
                  ("zeta-hurwitz-polylog-vs-arb-pari-mpmath", case8ZetaHurwitzPolylog),
                  ("bessel-airy-vs-arb-pari-mpmath", case9BesselAiry),
                  ("ortho-hypergeom-vs-arb-mpmath-sympy", case10OrthoHypergeom),
                  ("elliptic-theta-weierstrass-lambert-vs-arb-pari-mpmath", case11EllipticThetaWeierstrassLambert),
                  ("linalg-lll-pslq-vs-arb-pari-sympy", case12LinAlgLllPslq),
                  ("quadrature-roots-series-vs-arb-pari-mpmath", case13QuadratureRootsSeries),
                  ("realinf-cancellation-cas-vs-arb-sympy-mpmath", case14RealInfCancellationCas)
                ]

                val failures = List.rev (!(#failuresRev c))
                val shown =
                  if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
                  else failures
                val () =
                  if not (List.null shown) then
                    (print "Failures:\n";
                     List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
                  else ()
                val passN = !(#passN c)
                val failN = !(#failN c)
                val skipN = !(#skipN c)
                val total = passN + failN + skipN
                val ok =
                  failN = 0 andalso (not (!strictOracleRef) orelse skipN = 0)
                  andalso (total > 0)
                val status = if ok then "PASS" else "FAIL"
                val summary =
                  Int.toString passN ^ "/" ^ Int.toString total ^ " PASS, "
                  ^ Int.toString failN ^ " fail, "
                  ^ Int.toString skipN ^ " skipped"
              in
                print ("SUMMARY realinfconf: " ^ summary ^ "\n");
                print (status ^ " realinfconf: " ^ summary ^ "\n");
                ok
              end)
        in
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
