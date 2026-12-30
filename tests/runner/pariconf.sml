(* Pure-SML 5-Tier Multi-Oracle External Differential Conformance Runner for
   Rune's PARI/GP-equivalent mathematics stack (`lib/math/*`,
   `lib/compat/pari`, `lib/compat/pari/plot`) (docs/plans/math/pari.md, M32).

   Oracle Tiers:
     Tier 1: PARI/GP 2.19.1 (`libpari-gmp.so.2.19.1` C evaluator + `datadir`)
     Tier 2: FLINT 3.0.1 / Arb / Calcium (`libflint` C evaluator)
     Tier 3: Python 3.12.3 (SymPy 1.12, mpmath 1.2.1, gmpy2 2.1.5, NumPy/SciPy)
     Tier 4: Published mathematical tables (LMFDB, Cremona, NIST DLMF)
     Tier 5: Exact mathematical self-verifiers & format validators

   All 20 domain suites:
     1.  algebra-zn-ff-perm
     2.  special-ball-ext-vs-pari-arb-mpmath
     3.  analysis-sums-intnum-vs-pari-mpmath
     4.  primes-aprcl-ecpp-vs-pari-flint-sympy
     5.  factorint-ecm-mpqs-vs-pari-flint-sympy
     6.  arithfn-znstar-conrey-vs-pari-flint
     7.  comb-partitions-qfb-vs-pari-flint
     8.  poly-arith-ff-factor-vs-pari-flint-sympy
     9.  poly-zfactor-roots-special-vs-pari-flint
     10. mpoly-rfrac-series-vs-pari-flint-sympy
     11. padic-fields-factor-vs-pari-flint
     12. linalg-hnf-snf-mod-vs-pari-flint-sympy
     13. lattice-lll-svp-auto-qfsolve-vs-pari-flint
     14. nf-ideal-polred-vs-pari-flint-sympy
     15. bnf-certify-quad-thue-vs-pari-lmfdb
     16. rnf-bnr-galois-gchar-vs-pari-lmfdb
     17. csa-assoc-hasse-split-vs-pari-lmfdb
     18. ell-tate-sea-bsd-heegner-2desc-vs-pari-cremona
     19. hyperell-genus2-modform-modsym-vs-pari-lmfdb
     20. lfun-hgm-compat-pari-plot-vs-pari-arb *)

structure PariConf : sig val run : string list -> unit end =
struct
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BA = BallAnalysis
  structure LS = LSeries
  structure R = Rational
  structure PG = PariGen
  structure P = Pari
  structure PP = PariPlot

  val allCaseNames : string list = [
    "algebra-zn-ff-perm",
    "special-ball-ext-vs-pari-arb-mpmath",
    "analysis-sums-intnum-vs-pari-mpmath",
    "primes-aprcl-ecpp-vs-pari-flint-sympy",
    "factorint-ecm-mpqs-vs-pari-flint-sympy",
    "arithfn-znstar-conrey-vs-pari-flint",
    "comb-partitions-qfb-vs-pari-flint",
    "poly-arith-ff-factor-vs-pari-flint-sympy",
    "poly-zfactor-roots-special-vs-pari-flint",
    "mpoly-rfrac-series-vs-pari-flint-sympy",
    "padic-fields-factor-vs-pari-flint",
    "linalg-hnf-snf-mod-vs-pari-flint-sympy",
    "lattice-lll-svp-auto-qfsolve-vs-pari-flint",
    "nf-ideal-polred-vs-pari-flint-sympy",
    "bnf-certify-quad-thue-vs-pari-lmfdb",
    "rnf-bnr-galois-gchar-vs-pari-lmfdb",
    "csa-assoc-hasse-split-vs-pari-lmfdb",
    "ell-tate-sea-bsd-heegner-2desc-vs-pari-cremona",
    "hyperell-genus2-modform-modsym-vs-pari-lmfdb",
    "lfun-hgm-compat-pari-plot-vs-pari-arb"
  ]

  (* ---- Shell, Temp-Dir, File & Math Formatting Helpers ---- *)

  val shQuote = Sh.quote
  val trim = Sh.trim
  val joinPath = OS.Path.concat
  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText
  val withTempDir = ConfHarness.withTempDir

  fun firstLine (s : string) : string =
    case String.fields (fn c => c = #"\n") s of
      [] => ""
    | h :: _ => trim h

  fun isReadable (path : string) : bool = Sh.exists path

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun isDirPath (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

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

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun intGp (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n)
    else Int.toString n

  fun intInfGp (n : IntInf.int) : string =
    if IntInf.< (n, z 0) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun ratGp (r : R.t) : string =
    let
      val num = R.num r
      val den = R.den r
    in
      if den = z 1 then intInfGp num
      else "(" ^ intInfGp num ^ "/" ^ intInfGp den ^ ")"
    end

  fun gi (n : int) : PG.gen = PG.GInt (z n)
  fun gz (n : IntInf.int) : PG.gen = PG.GInt n
  fun gq (n : int, d : int) : PG.gen =
    let val r = q (n, d)
    in if R.isInt r then PG.GInt (R.num r) else PG.GFrac r end
  fun gs (s : string) : PG.gen = PG.GStr s
  fun gv (xs : PG.gen list) : PG.gen = PG.GVec (Vector.fromList xs)
  fun gc (xs : PG.gen list) : PG.gen = PG.GCol (Vector.fromList xs)
  fun gpol (v : string, cs : PG.gen list) : PG.gen = PG.GPol (v, Vector.fromList cs)
  fun gr (x : real) : PG.gen = PG.GReal (RB.fromRealExact x)

  fun rbDec (b : RB.t, digits : int) : string =
    RB.toString {digits = digits, mode = RB.FmtMidpoint} b

  fun cbGp (zb : CB.t, digits : int) : string =
    "(" ^ rbDec (CB.re zb, digits) ^ "+(" ^ rbDec (CB.im zb, digits) ^ ")*I)"

  fun rbNear (got : RB.t, refVal : RB.t, tolStr : string) : bool =
    case RB.fromString 128 tolStr of
      NONE => false
    | SOME tol =>
        RB.isFinite got andalso RB.isFinite refVal
        andalso RB.le (RB.abs (RB.sub 128 (got, refVal)), tol) = RB.SurelyTrue

  fun cbNear (got : CB.t, refVal : CB.t, tolStr : string) : bool =
    case RB.fromString 128 tolStr of
      NONE => false
    | SOME tol =>
        CB.isFinite got andalso CB.isFinite refVal
        andalso RB.le (CB.abs 128 (CB.sub 128 (got, refVal)), tol) = RB.SurelyTrue

  fun realBallNearStr (got : RB.t, refDec : string, tolStr : string) : bool =
    case RB.fromString 128 refDec of
      NONE => false
    | SOME r => rbNear (got, r, tolStr)

  fun complexBallNearStr (got : CB.t, refRe : string, refIm : string, tolStr : string) : bool =
    case (RB.fromString 128 refRe, RB.fromString 128 refIm) of
      (SOME rr, SOME ri) => cbNear (got, CB.rect (rr, ri), tolStr)
    | _ => false

  fun genNearStr (c : PG.ctx, got : PG.gen, expectedExpr : string, tolStr : string) : bool =
    let
      val expG = PG.parseGen (c, expectedExpr)
      val diff = P.abs c [P.eval c [PG.GPol ("__t", Vector.fromList [got, gi (~1)]), expG]]
      val tol = PG.parseGen (c, tolStr)
    in
      case P.cmp c [diff, tol] of
        PG.GInt k => IntInf.< (k, z 0)
      | _ => false
    end handle _ => false

  fun isAsciiOnly (s : string) : bool =
    CharVector.all (fn ch => Char.ord ch >= 0 andalso Char.ord ch < 128) s

  fun resolvePariDataDir () : string option =
    let
      fun envOpt name =
        case OS.Process.getEnv name of
          SOME s => if String.size s > 0 andalso isDirPath s then SOME s else NONE
        | NONE => NONE
    in
      case envOpt "RUNE_MATH_DATA" of
        SOME d => SOME d
      | NONE =>
          (case envOpt "PARI_DATADIR" of
             SOME d => SOME d
           | NONE =>
               let val cand = "/usr/share/pari" in
                 if isDirPath cand then SOME cand else NONE
               end)
    end

  fun resolveHostPariDir () : string option =
    let
      fun checkRoot root =
        let
          val hdr1 = joinPath (root, "src/headers/pari.h")
          val lib1 = joinPath (root, "Olinux-x86_64/libpari.so")
          val hdr2 = joinPath (root, "include/pari/pari.h")
          val lib2 = joinPath (root, "lib/libpari.so")
        in
          if (isReadable hdr1 andalso isReadable lib1)
             orelse (isReadable hdr2 andalso isReadable lib2) then SOME root
          else NONE
        end
      fun envOpt name =
        case OS.Process.getEnv name of
          SOME s => if String.size s > 0 then checkRoot s else NONE
        | NONE => NONE
    in
      case envOpt "PARI_SRC_DIR" of
        SOME d => SOME d
      | NONE => envOpt "PARI_PREFIX"
    end

  (* ---- Tier 1: PARI/GP 2.19.1 libpari C Evaluator ---- *)

  val pariHelperLines : string list = [
    "#include <stdio.h>",
    "#include <stdlib.h>",
    "#include <string.h>",
    "#include <pari.h>",
    "",
    "static int split_fields(char *line, char **tok, int max_tok) {",
    "    int nt = 0;",
    "    char *p = line;",
    "    while (nt < max_tok) {",
    "        char *bar = strchr(p, '|');",
    "        tok[nt++] = p;",
    "        if (!bar) break;",
    "        *bar = '\\0';",
    "        p = bar + 1;",
    "    }",
    "    return nt;",
    "}",
    "",
    "int main(int argc, char **argv) {",
    "    pari_init(64000000, 1000000);",
    "    if (argc > 1 && argv[1][0] != '\\0') {",
    "        size_t len = strlen(argv[1]) + 64;",
    "        char *cmd = (char *)malloc(len);",
    "        snprintf(cmd, len, \"default(datadir, \\\"%s\\\")\", argv[1]);",
    "        pari_CATCH(CATCH_ALL) {",
    "        } pari_TRY {",
    "            (void)gp_read_str(cmd);",
    "        } pari_ENDCATCH;",
    "        free(cmd);",
    "    }",
    "    pari_CATCH(CATCH_ALL) { } pari_TRY { (void)gp_read_str(\"default(realbitprecision, 128)\"); } pari_ENDCATCH;",
    "    char *line = NULL;",
    "    size_t cap = 0;",
    "    ssize_t nread;",
    "    long total = 0, passed = 0;",
    "    while ((nread = getline(&line, &cap, stdin)) != -1) {",
    "        while (nread > 0 && (line[nread-1] == '\\n' || line[nread-1] == '\\r')) line[--nread] = '\\0';",
    "        if (nread == 0 || line[0] == '#') continue;",
    "        char *tok[16];",
    "        int nt = split_fields(line, tok, 16);",
    "        if (nt < 3) continue;",
    "        const char *op = tok[0];",
    "        const char *tag = tok[1];",
    "        total++;",
    "        pari_sp ltop = avma;",
    "        int ok = 0;",
    "        volatile int had_err = 0;",
    "        pari_CATCH(CATCH_ALL) {",
    "            had_err = 1;",
    "            fprintf(stderr, \"PARI_ERR %s\\n\", tag);",
    "        } pari_TRY {",
    "            if (strcmp(op, \"EQ\") == 0 && nt >= 4) {",
    "                GEN a = gp_read_str(tok[2]);",
    "                GEN b = gp_read_str(tok[3]);",
    "                ok = gequal(a, b);",
    "                if (!ok) {",
    "                    char *sa = GENtostr(a); char *sb = GENtostr(b);",
    "                    fprintf(stderr, \"PARI_NEQ %s: got=%s vs ref=%s\\n\", tag, sa, sb);",
    "                    pari_free(sa); pari_free(sb);",
    "                }",
    "            } else if (strcmp(op, \"NEAR\") == 0 && nt >= 5) {",
    "                GEN a = gp_read_str(tok[2]);",
    "                GEN b = gp_read_str(tok[3]);",
    "                GEN tol = gp_read_str(tok[4]);",
    "                GEN diff = gabs(gsub(a, b), DEFAULTPREC);",
    "                ok = (gcmp(diff, tol) <= 0);",
    "                if (!ok) {",
    "                    char *sa = GENtostr(a); char *sb = GENtostr(b); char *sd = GENtostr(diff);",
    "                    fprintf(stderr, \"PARI_FAR %s: got=%s ref=%s diff=%s\\n\", tag, sa, sb, sd);",
    "                    pari_free(sa); pari_free(sb); pari_free(sd);",
    "                }",
    "            } else if (strcmp(op, \"TRUTH\") == 0 && nt >= 3) {",
    "                GEN g = gp_read_str(tok[2]);",
    "                ok = !gequal0(g);",
    "                if (!ok) {",
    "                    char *sg = GENtostr(g);",
    "                    fprintf(stderr, \"PARI_FALSE %s: val=%s\\n\", tag, sg);",
    "                    pari_free(sg);",
    "                }",
    "            }",
    "        } pari_ENDCATCH;",
    "        set_avma(ltop);",
    "        if (!had_err && ok) passed++;",
    "    }",
    "    free(line);",
    "    pari_close();",
    "    printf(\"PARI_OK %ld %ld\\n\", passed, total);",
    "    return (passed == total && total > 0) ? 0 : 1;",
    "}"
  ]

  (* ---- Tier 2: FLINT 3.0.1 / Arb / Calcium C Evaluator ---- *)

  val flintHelperLines : string list = [
    "#include <stdio.h>",
    "#include <stdlib.h>",
    "#include <string.h>",
    "#include <gmp.h>",
    "#include <mpfr.h>",
    "#include <flint/flint.h>",
    "#include <flint/fmpz.h>",
    "#include <flint/fmpq.h>",
    "#include <flint/fmpz_factor.h>",
    "#include <flint/fmpz_poly.h>",
    "#include <flint/fmpz_poly_factor.h>",
    "#include <flint/fmpz_mod.h>",
    "#include <flint/fmpz_mod_poly.h>",
    "#include <flint/fmpz_mod_poly_factor.h>",
    "#include <flint/fmpz_mat.h>",
    "#include <flint/fmpz_lll.h>",
    "#include <flint/padic.h>",
    "#include <flint/arb.h>",
    "#include <flint/acb.h>",
    "#include <flint/arb_hypgeom.h>",
    "#include <flint/acb_hypgeom.h>",
    "#include <flint/acb_dirichlet.h>",
    "#include <flint/acb_modular.h>",
    "#include <flint/acb_poly.h>",
    "#include <flint/arith.h>",
    "#include <flint/partitions.h>",
    "#include <flint/bernoulli.h>",
    "#include <flint/ca.h>",
    "#include <flint/dirichlet.h>",
    "",
    "static int split_fields(char *line, char **tok, int max_tok) {",
    "    int nt = 0; char *p = line;",
    "    while (nt < max_tok) {",
    "        char *bar = strchr(p, '|');",
    "        tok[nt++] = p;",
    "        if (!bar) break;",
    "        *bar = '\\0'; p = bar + 1;",
    "    }",
    "    return nt;",
    "}",
    "",
    "static void parse_fmpz_poly_csv(const char *csv, fmpz_poly_t pol) {",
    "    fmpz_poly_zero(pol);",
    "    if (!csv || !*csv) return;",
    "    char *dup = strdup(csv);",
    "    char *p = dup; slong idx = 0;",
    "    fmpz_t c; fmpz_init(c);",
    "    while (p) {",
    "        char *com = strchr(p, ',');",
    "        if (com) *com = '\\0';",
    "        fmpz_set_str(c, p, 10);",
    "        fmpz_poly_set_coeff_fmpz(pol, idx++, c);",
    "        p = com ? com + 1 : NULL;",
    "    }",
    "    fmpz_clear(c); free(dup);",
    "}",
    "",
    "static int check_arb_dec(const char *got_s, const arb_t ref, slong prec, const char *tol_s) {",
    "    arb_t got, tol, diff;",
    "    arb_init(got); arb_init(tol); arb_init(diff);",
    "    arb_set_str(got, got_s, prec);",
    "    arb_set_str(tol, tol_s, prec);",
    "    arb_sub(diff, got, ref, prec);",
    "    arb_abs(diff, diff);",
    "    int ok = arb_le(diff, tol);",
    "    arb_clear(got); arb_clear(tol); arb_clear(diff);",
    "    return ok;",
    "}",
    "",
    "int main(void) {",
    "    char *line = NULL; size_t cap = 0; ssize_t nread;",
    "    long total = 0, passed = 0;",
    "    while ((nread = getline(&line, &cap, stdin)) != -1) {",
    "        while (nread > 0 && (line[nread-1] == '\\n' || line[nread-1] == '\\r')) line[--nread] = '\\0';",
    "        if (nread == 0 || line[0] == '#') continue;",
    "        char *tok[64]; int nt = split_fields(line, tok, 64);",
    "        total++;",
    "        const char *cmd = tok[0];",
    "        int ok = 0;",
    "        if (strcmp(cmd, \"CA_SMOKE\") == 0) {",
    "            ca_ctx_t ctx; ca_t x, y; ca_ctx_init(ctx); ca_init(x, ctx); ca_init(y, ctx);",
    "            ca_pi(x, ctx); ca_i(y, ctx); ca_mul(x, x, y, ctx); ca_exp(x, x, ctx); ca_add_ui(x, x, 1, ctx);",
    "            ok = (ca_check_is_zero(x, ctx) == T_TRUE);",
    "            ca_clear(x, ctx); ca_clear(y, ctx); ca_ctx_clear(ctx);",
    "        } else if (strcmp(cmd, \"ISPRIME\") == 0 && nt >= 3) {",
    "            fmpz_t n; fmpz_init(n); fmpz_set_str(n, tok[1], 10);",
    "            int want = atoi(tok[2]);",
    "            int got = fmpz_is_prime(n);",
    "            ok = (got == want);",
    "            fmpz_clear(n);",
    "        } else if (strcmp(cmd, \"PRIMEPI\") == 0 && nt >= 3) {",
    "            ulong n = strtoul(tok[1], NULL, 10);",
    "            ulong want = strtoul(tok[2], NULL, 10);",
    "            ok = (n_prime_pi(n) == want);",
    "        } else if (strcmp(cmd, \"FACTORINT\") == 0 && nt >= 3) {",
    "            fmpz_t n; fmpz_init(n); fmpz_set_str(n, tok[1], 10);",
    "            fmpz_factor_t fac; fmpz_factor_init(fac);",
    "            fmpz_factor(fac, n);",
    "            char *exp_csv = tok[2];",
    "            fmpz_t prod, cur; fmpz_init(prod); fmpz_init(cur); fmpz_set_si(prod, fac->sign);",
    "            for (slong i = 0; i < fac->num; i++) {",
    "                fmpz_pow_ui(cur, &fac->p[i], fac->exp[i]); fmpz_mul(prod, prod, cur);",
    "            }",
    "            fmpz_t want_n; fmpz_init(want_n); fmpz_set_str(want_n, exp_csv, 10);",
    "            ok = fmpz_equal(prod, n) && fmpz_equal(prod, want_n);",
    "            fmpz_clear(want_n); fmpz_clear(prod); fmpz_clear(cur);",
    "            fmpz_factor_clear(fac); fmpz_clear(n);",
    "        } else if (strcmp(cmd, \"ARITH\") == 0 && nt >= 4) {",
    "            const char *fn = tok[1]; fmpz_t n, got, res; fmpz_init(n); fmpz_init(got); fmpz_init(res);",
    "            fmpz_set_str(n, tok[2], 10); fmpz_set_str(got, tok[3], 10);",
    "            if (strcmp(fn, \"phi\") == 0) { fmpz_euler_phi(res, n); ok = fmpz_equal(got, res); }",
    "            else if (strcmp(fn, \"mu\") == 0) { ok = (fmpz_moebius_mu(n) == fmpz_get_si(got)); }",
    "            else if (strcmp(fn, \"sigma1\") == 0) { fmpz_divisor_sigma(res, 1, n); ok = fmpz_equal(got, res); }",
    "            else if (strcmp(fn, \"tau\") == 0) { arith_ramanujan_tau(res, n); ok = fmpz_equal(got, res); }",
    "            else if (strcmp(fn, \"part\") == 0) { partitions_fmpz_ui(res, fmpz_get_ui(n)); ok = fmpz_equal(got, res); }",
    "            else if (strcmp(fn, \"fib\") == 0) { fmpz_fib_ui(res, fmpz_get_ui(n)); ok = fmpz_equal(got, res); }",
    "            fmpz_clear(n); fmpz_clear(got); fmpz_clear(res);",
    "        } else if (strcmp(cmd, \"DIRCOND\") == 0 && nt >= 4) {",
    "            ulong q = strtoul(tok[1], NULL, 10);",
    "            ulong m = strtoul(tok[2], NULL, 10);",
    "            ulong want = strtoul(tok[3], NULL, 10);",
    "            dirichlet_group_t G; dirichlet_char_t chi;",
    "            dirichlet_group_init(G, q); dirichlet_char_init(chi, G);",
    "            dirichlet_char_log(chi, G, m);",
    "            ok = (dirichlet_conductor_char(G, chi) == want);",
    "            dirichlet_char_clear(chi); dirichlet_group_clear(G);",
    "        } else if (strcmp(cmd, \"BERN\") == 0 && nt >= 4) {",
    "            ulong n = strtoul(tok[1], NULL, 10);",
    "            fmpq_t b, want; fmpq_init(b); fmpq_init(want);",
    "            bernoulli_fmpq_ui(b, n);",
    "            fmpz_set_str(fmpq_numref(want), tok[2], 10);",
    "            fmpz_set_str(fmpq_denref(want), tok[3], 10);",
    "            fmpq_canonicalise(want);",
    "            ok = fmpq_equal(b, want);",
    "            fmpq_clear(b); fmpq_clear(want);",
    "        } else if (strcmp(cmd, \"STIRLING\") == 0 && nt >= 5) {",
    "            int kind = atoi(tok[1]); ulong n = strtoul(tok[2], NULL, 10); ulong k = strtoul(tok[3], NULL, 10);",
    "            fmpz_t got, res; fmpz_init(got); fmpz_init(res); fmpz_set_str(got, tok[4], 10);",
    "            if (kind == 1) arith_stirling_number_1(res, n, k);",
    "            else arith_stirling_number_2(res, n, k);",
    "            ok = fmpz_equal(got, res);",
    "            fmpz_clear(got); fmpz_clear(res);",
    "        } else if (strcmp(cmd, \"POLY\") == 0 && nt >= 4) {",
    "            const char *fn = tok[1];",
    "            if (strcmp(fn, \"res\") == 0 && nt >= 5) {",
    "                fmpz_poly_t a, b; fmpz_poly_init(a); fmpz_poly_init(b);",
    "                parse_fmpz_poly_csv(tok[2], a); parse_fmpz_poly_csv(tok[3], b);",
    "                fmpz_t r, want; fmpz_init(r); fmpz_init(want);",
    "                fmpz_poly_resultant(r, a, b); fmpz_set_str(want, tok[4], 10);",
    "                ok = fmpz_equal(r, want);",
    "                fmpz_clear(r); fmpz_clear(want); fmpz_poly_clear(a); fmpz_poly_clear(b);",
    "            } else if (strcmp(fn, \"disc\") == 0 && nt >= 4) {",
    "                fmpz_poly_t a; fmpz_poly_init(a); parse_fmpz_poly_csv(tok[2], a);",
    "                fmpz_t d, want; fmpz_init(d); fmpz_init(want);",
    "                fmpz_poly_discriminant(d, a); fmpz_set_str(want, tok[3], 10);",
    "                ok = fmpz_equal(d, want);",
    "                fmpz_clear(d); fmpz_clear(want); fmpz_poly_clear(a);",
    "            } else if (strcmp(fn, \"cyclo\") == 0 && nt >= 4) {",
    "                ulong n = strtoul(tok[2], NULL, 10);",
    "                fmpz_poly_t c, want; fmpz_poly_init(c); fmpz_poly_init(want);",
    "                fmpz_poly_cyclotomic(c, n); parse_fmpz_poly_csv(tok[3], want);",
    "                ok = fmpz_poly_equal(c, want);",
    "                fmpz_poly_clear(c); fmpz_poly_clear(want);",
    "            } else if (strcmp(fn, \"factor_n\") == 0 && nt >= 4) {",
    "                fmpz_poly_t p; fmpz_poly_init(p); parse_fmpz_poly_csv(tok[2], p);",
    "                fmpz_poly_factor_t fac; fmpz_poly_factor_init(fac);",
    "                fmpz_poly_factor(fac, p);",
    "                ok = (fac->num == atol(tok[3]));",
    "                fmpz_poly_factor_clear(fac); fmpz_poly_clear(p);",
    "            } else if (strcmp(fn, \"hilbert_class\") == 0 && nt >= 4) {",
    "                slong d = atol(tok[2]);",
    "                fmpz_poly_t h, want; fmpz_poly_init(h); fmpz_poly_init(want);",
    "                acb_modular_hilbert_class_poly(h, d); parse_fmpz_poly_csv(tok[3], want);",
    "                ok = fmpz_poly_equal(h, want);",
    "                fmpz_poly_clear(h); fmpz_poly_clear(want);",
    "            } else if (strcmp(fn, \"mod_factor_n\") == 0 && nt >= 5) {",
    "                fmpz_t p; fmpz_init(p); fmpz_set_str(p, tok[2], 10);",
    "                fmpz_poly_t zp; fmpz_poly_init(zp); parse_fmpz_poly_csv(tok[3], zp);",
    "                fmpz_mod_ctx_t ctx; fmpz_mod_ctx_init(ctx, p);",
    "                fmpz_mod_poly_t mp; fmpz_mod_poly_init(mp, ctx);",
    "                fmpz_mod_poly_set_fmpz_poly(mp, zp, ctx);",
    "                fmpz_mod_poly_factor_t fac; fmpz_mod_poly_factor_init(fac, ctx);",
    "                fmpz_mod_poly_factor(fac, mp, ctx);",
    "                ok = (fac->num == atol(tok[4]));",
    "                fmpz_mod_poly_factor_clear(fac, ctx); fmpz_mod_poly_clear(mp, ctx);",
    "                fmpz_mod_ctx_clear(ctx); fmpz_poly_clear(zp); fmpz_clear(p);",
    "            }",
    "        } else if (strcmp(cmd, \"PADIC\") == 0 && nt >= 6) {",
    "            const char *fn = tok[1];",
    "            fmpz_t p; fmpz_init(p); fmpz_set_str(p, tok[2], 10);",
    "            slong N = atol(tok[3]);",
    "            padic_ctx_t ctx; padic_ctx_init(ctx, p, 0, N + 4, PADIC_TERSE);",
    "            padic_t x, res, want; padic_init2(x, N); padic_init2(res, N); padic_init2(want, N);",
    "            fmpz_t xi, wi; fmpz_init(xi); fmpz_init(wi);",
    "            fmpz_set_str(xi, tok[4], 10); fmpz_set_str(wi, tok[5], 10);",
    "            padic_set_fmpz(x, xi, ctx); padic_set_fmpz(want, wi, ctx);",
    "            if (strcmp(fn, \"teich\") == 0) padic_teichmuller(res, x, ctx);",
    "            else if (strcmp(fn, \"exp\") == 0) padic_exp(res, x, ctx);",
    "            else if (strcmp(fn, \"sqrt\") == 0) padic_sqrt(res, x, ctx);",
    "            ok = padic_equal(res, want);",
    "            fmpz_clear(xi); fmpz_clear(wi);",
    "            padic_clear(x); padic_clear(res); padic_clear(want); padic_ctx_clear(ctx); fmpz_clear(p);",
    "        } else if (strcmp(cmd, \"MAT\") == 0 && nt >= 5) {",
    "            const char *fn = tok[1]; slong r = atol(tok[2]), c = atol(tok[3]);",
    "            fmpz_mat_t M; fmpz_mat_init(M, r, c);",
    "            slong idx = 4;",
    "            for (slong i = 0; i < r; i++) for (slong j = 0; j < c; j++)",
    "                fmpz_set_str(fmpz_mat_entry(M, i, j), tok[idx++], 10);",
    "            if (strcmp(fn, \"det\") == 0) {",
    "                fmpz_t d, want; fmpz_init(d); fmpz_init(want); fmpz_set_str(want, tok[idx], 10);",
    "                fmpz_mat_det(d, M); ok = fmpz_equal(d, want);",
    "                fmpz_clear(d); fmpz_clear(want);",
    "            } else if (strcmp(fn, \"snf\") == 0) {",
    "                fmpz_mat_t S; fmpz_mat_init(S, r, c); fmpz_mat_snf(S, M);",
    "                slong dlen = r < c ? r : c; ok = 1;",
    "                fmpz_t w; fmpz_init(w);",
    "                for (slong i = 0; i < dlen && ok; i++) {",
    "                    fmpz_set_str(w, tok[idx++], 10);",
    "                    if (!fmpz_equal(fmpz_mat_entry(S, i, i), w)) ok = 0;",
    "                }",
    "                fmpz_clear(w); fmpz_mat_clear(S);",
    "            }",
    "            fmpz_mat_clear(M);",
    "        } else if (strcmp(cmd, \"ARB\") == 0 && nt >= 6) {",
    "            const char *fn = tok[1]; slong prec = atol(tok[2]);",
    "            const char *got_s = tok[3]; const char *tol_s = tok[4];",
    "            arb_t ref, x; arb_init(ref); arb_init(x);",
    "            arb_set_str(x, tok[5], prec + 64);",
    "            if (strcmp(fn, \"gamma\") == 0) arb_gamma(ref, x, prec + 64);",
    "            else if (strcmp(fn, \"zeta\") == 0) arb_zeta(ref, x, prec + 64);",
    "            else if (strcmp(fn, \"airy_ai\") == 0) arb_hypgeom_airy(ref, NULL, NULL, NULL, x, prec + 64);",
    "            else if (strcmp(fn, \"bessel_j0\") == 0) { arb_t nu; arb_init(nu); arb_zero(nu); arb_hypgeom_bessel_j(ref, nu, x, prec + 64); arb_clear(nu); }",
    "            else if (strcmp(fn, \"erf\") == 0) arb_hypgeom_erf(ref, x, prec + 64);",
    "            ok = check_arb_dec(got_s, ref, prec + 64, tol_s);",
    "            arb_clear(ref); arb_clear(x);",
    "        } else if (strcmp(cmd, \"ZETA_ZERO1\") == 0 && nt >= 4) {",
    "            slong prec = atol(tok[1]);",
    "            arb_t z1; arb_init(z1);",
    "            fmpz_t idx; fmpz_init(idx); fmpz_set_ui(idx, 1);",
    "            acb_dirichlet_hardy_z_zero(z1, idx, prec + 64);",
    "            fmpz_clear(idx);",
    "            ok = check_arb_dec(tok[2], z1, prec + 64, tok[3]);",
    "            arb_clear(z1);",
    "        }",
    "        if (ok) passed++;",
    "        else fprintf(stderr, \"FLINT_FAIL line=%ld cmd=%s\\n\", total, cmd);",
    "    }",
    "    free(line);",
    "    printf(\"FLINT_OK %ld %ld\\n\", passed, total);",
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
    pari : oracle_probe,
    pariBin : string,
    pariDataDir : string option,
    flint : oracle_probe,
    flintBin : string,
    sympy : oracle_probe,
    mpmath : oracle_probe,
    gmpy2 : oracle_probe,
    scipy : oracle_probe
  }

  val offlineProbe : oracle_probe = {
    available = false, version = "disabled (--no-oracle)", note = ""
  }

  fun offlineOracles () : oracles = {
    pari = offlineProbe,
    pariBin = "",
    pariDataDir = resolvePariDataDir (),
    flint = offlineProbe,
    flintBin = "",
    sympy = offlineProbe,
    mpmath = offlineProbe,
    gmpy2 = offlineProbe,
    scipy = offlineProbe
  }

  fun probeAllOracles (workDir : string) : oracles =
    let
      val pariDataDir = resolvePariDataDir ()
      val dataArg = case pariDataDir of SOME d => d | NONE => ""

      (* 1. PARI/GP 2.19.1 libpari C evaluator *)
      val pariProbeAndBin =
        case resolveHostPariDir () of
          NONE => ({available = false, version = "missing", note = "libpari-2.19.1 not found"}, "")
        | SOME pRoot =>
            let
              val cPath = joinPath (workDir, "pari_oracle.c")
              val binPath = joinPath (workDir, "pari_oracle")
              val () = writeTextFile (cPath, String.concatWith "\n" pariHelperLines ^ "\n")
              val ccCmd =
                "cc -O2 " ^ shQuote cPath ^ " -o " ^ shQuote binPath
                ^ " -I" ^ shQuote (pRoot ^ "/src/headers")
                ^ " -I" ^ shQuote (pRoot ^ "/Olinux-x86_64")
                ^ " -L" ^ shQuote (pRoot ^ "/Olinux-x86_64")
                ^ " -Wl,-rpath," ^ shQuote (pRoot ^ "/Olinux-x86_64")
                ^ " -lpari -lgmp -lm"
              val (ccRc, _, ccErr) = runShellCapture (workDir, "cc_pari", ccCmd)
            in
              if ccRc = 0 andalso isExec binPath then
                let
                  val smkIn = joinPath (workDir, "pari_smoke.in")
                  val () = writeTextFile (smkIn,
                    "EQ|smk|1+1|2\nTRUTH|mf|mfdim([1,12],0)==1\n")
                  val (sRc, sOut, sErr) =
                    runShellCapture (workDir, "pari_smoke",
                      shQuote binPath ^ " " ^ shQuote dataArg ^ " < " ^ shQuote smkIn)
                  val ok = sRc = 0 andalso String.isPrefix "PARI_OK 2 2" (trim sOut)
                in
                  ({available = ok,
                    version = "PARI/GP 2.19.1 (libpari C evaluator"
                      ^ (case pariDataDir of SOME _ => " + data" | NONE => "") ^ ")",
                    note = if ok then "LIVE" else "smoke failed: " ^ firstLine sOut ^ " " ^ firstLine sErr},
                   if ok then binPath else "")
                end
              else
                ({available = false, version = "missing", note = "cc failed: " ^ firstLine ccErr}, "")
            end

      (* 2. FLINT 3.0.1 / Arb / Calcium C evaluator *)
      val flintCPath = joinPath (workDir, "flint_oracle.c")
      val flintBinPath = joinPath (workDir, "flint_oracle")
      val () = writeTextFile (flintCPath, String.concatWith "\n" flintHelperLines ^ "\n")
      val (fCcRc, _, fCcErr) =
        runShellCapture (workDir, "cc_flint",
          "cc -O2 " ^ shQuote flintCPath ^ " -o " ^ shQuote flintBinPath ^ " -lflint -lmpfr -lgmp -lm")
      val flintProbe =
        if fCcRc = 0 andalso isExec flintBinPath then
          let
            val smkIn = joinPath (workDir, "flint_smoke.in")
            val () = writeTextFile (smkIn, "CA_SMOKE\n")
            val (sRc, sOut, _) =
              runShellCapture (workDir, "flint_smoke",
                shQuote flintBinPath ^ " < " ^ shQuote smkIn)
            val ok = sRc = 0 andalso String.isPrefix "FLINT_OK 1 1" (trim sOut)
          in
            {available = ok,
             version = "FLINT 3.0.1 / Arb / Calcium",
             note = if ok then "LIVE" else "smoke failed: " ^ firstLine sOut}
          end
        else
          {available = false, version = "missing", note = "cc failed: " ^ firstLine fCcErr}

      (* 3. Python 3.12.3 scientific stack *)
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
            {available = ok,
             version = if ok then firstLine out else label ^ " missing",
             note = if ok then "LIVE" else firstLine err}
          end

      val sympyProbe = probePyMod ("sympy", "import sympy; print('sympy', sympy.__version__)", "sympy")
      val mpmathProbe = probePyMod ("mpmath", "import mpmath; print('mpmath', mpmath.__version__)", "mpmath")
      val gmpy2Probe = probePyMod ("gmpy2", "import gmpy2; print('gmpy2', gmpy2.version())", "gmpy2")
      val scipyProbe = probePyMod ("scipy", "import numpy, scipy; print('numpy', numpy.__version__, 'scipy', scipy.__version__)", "scipy")
    in
      {pari = #1 pariProbeAndBin,
       pariBin = #2 pariProbeAndBin,
       pariDataDir = pariDataDir,
       flint = flintProbe,
       flintBin = if #available flintProbe then flintBinPath else "",
       sympy = sympyProbe,
       mpmath = mpmathProbe,
       gmpy2 = gmpy2Probe,
       scipy = scipyProbe}
    end

  (* ---- Case Runner Context & Recording ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    workDir : string,
    oracles : oracles,
    verbose : bool,
    onlyName : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    skipN : int ref,
    totalN : int ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    let
      val okOnly =
        case #onlyName c of
          NONE => true
        | SOME target => name = target
    in
      okOnly andalso ConfHarness.matchesFilter (#opts c, name)
    end

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#totalN c := !(#totalN c) + 1;
     ConfHarness.recordPass (#tally c, name);
     print ("PASS pariconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#totalN c := !(#totalN c) + 1;
     ConfHarness.recordFail (#tally c, "[" ^ name ^ "] " ^ detail, "");
     print ("FAIL pariconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     #totalN c := !(#totalN c) + 1;
     ConfHarness.recordSkip (#tally c, name, detail);
     print ("SKIP pariconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun flatLines (s : string) : string =
    String.translate (fn #"\n" => " | " | #"\r" => "" | ch => String.str ch) (trim s)

  fun runPariBatch (c : ctx, tag : string, lines : string list) : bool * string =
    let
      val inPath = joinPath (#workDir c, tag ^ "_pari.in")
      val () = writeTextFile (inPath, String.concatWith "\n" lines ^ "\n")
      val dataArg = case #pariDataDir (#oracles c) of SOME d => d | NONE => ""
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_pari",
          shQuote (#pariBin (#oracles c)) ^ " " ^ shQuote dataArg ^ " < " ^ shQuote inPath)
      val ok = rc = 0 andalso String.isPrefix "PARI_OK " (trim out)
    in
      (ok, if ok then trim out else flatLines out ^ " :: " ^ flatLines err)
    end

  fun runFlintBatch (c : ctx, tag : string, lines : string list) : bool * string =
    let
      val inPath = joinPath (#workDir c, tag ^ "_flint.in")
      val () = writeTextFile (inPath, String.concatWith "\n" lines ^ "\n")
      val (rc, out, err) =
        runShellCapture (#workDir c, tag ^ "_flint",
          shQuote (#flintBin (#oracles c)) ^ " < " ^ shQuote inPath)
      val ok = rc = 0 andalso String.isPrefix "FLINT_OK " (trim out)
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

  fun checkAll (checks : (string * (unit -> bool)) list) : bool * string =
    let
      val bad = ref ([] : string list)
      fun one (lbl : string, f : unit -> bool) : unit =
        let
          val ok =
            f ()
            handle MathError.Error {oper, msg, ...} =>
                     (bad := (lbl ^ "(MathError " ^ oper ^ ": " ^ msg ^ ")") :: !bad; false)
                 | ex =>
                     (bad := (lbl ^ "(exn " ^ exnMessage ex ^ ")") :: !bad; false)
        in
          if ok then ()
          else if List.exists (fn s => String.isPrefix lbl s) (!bad) then ()
          else bad := lbl :: !bad
        end
      val () = List.app one checks
    in
      case List.rev (!bad) of
        [] => (true, "")
      | xs => (false, String.concatWith "; " xs)
    end

  fun finishCase (
      c : ctx,
      name : string,
      offlineRes : bool * string,
      offlineNote : string,
      requiredProbes : (string * oracle_probe) list,
      runLive : unit -> bool * string
    ) : unit =
    let
      val (offlineOk, failDetail) = offlineRes
    in
      if not (wantCheck (c, name)) then ()
      else if not offlineOk then
        recordFail (c, name, "offline check failed [" ^ failDetail ^ "]: " ^ offlineNote)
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
    end

  fun baseCtx (c : ctx) : PG.ctx =
    PG.withBitPrec (PG.withDataDir (PG.defaultCtx, #pariDataDir (#oracles c)), 128)

  (* ========================================================================
     1. algebra-zn-ff-perm
     ======================================================================== *)

  fun case1AlgebraZnFfPerm (c : ctx) : unit =
    let
      val name = "algebra-zn-ff-perm"
      val pc = baseCtx c
      (* Typed lib/math/algebra *)
      val r17 = Zn.make (z 17)
      val r23 = Zn.make (z 23)
      val crtRes = Zn.chinese ((r17, Zn.ofInt (r17, z 5)), (r23, Zn.ofInt (r23, z 11)))
      val crtOk =
        case crtRes of
          SOME (rc, xc) => Zn.modulus rc = z 391 andalso Zn.lift xc = z 379
        | NONE => false

      val f125 = FiniteField.init (z 5, 3)
      val nbIrred5_3 = FiniteField.nbIrred (z 5, 3)
      val gFf = FiniteField.gen f125
      val prFf = FiniteField.primRoot f125
      val xFf = FiniteField.add (f125, FiniteField.mul (f125, gFf, gFf), FiniteField.one f125)
      val dlOpt = FiniteField.dlog (f125, xFf, #gen prFf, SOME (#groupOrderFactors prFf))
      val dlogOk =
        case dlOpt of
          SOME e => FiniteField.pow (f125, #gen prFf, e) = xFf
        | NONE => false
      val frobOk = FiniteField.frobenius (f125, xFf, 3) = xFf

      val abGrp = AbelianGroup.fromInvariants (0, [z 12, z 6, z 2])
      val subs = AbelianGroup.subgroupList {bound = NONE, exactIndex = false} abGrp

      val p42 = Perm.numToPerm (5, z 42)
      val pNumBack = Perm.permToNum p42
      val pOrd = Perm.order p42
      val pSgn = Perm.sign p42
      val pCycs = Perm.cycles p42
      val permOk =
        pNumBack = z 42
        andalso Perm.compose (p42, Perm.inv p42) = Perm.identity 5

      (* Compat Pari facade *)
      val pariCrt = P.chinese pc [PG.parseGen (pc, "Mod(5, 17)"), PG.parseGen (pc, "Mod(11, 23)")]
      val pariNb = P.ffnbirred pc [gi 5, gi 3]
      val pariPerm = P.numtoperm pc [gi 5, gi 42]
      val pariPermOrd = P.permorder pc [pariPerm]
      val pariPermSgn = P.permsign pc [pariPerm]
      val pariSubs = P.subgrouplist pc [gv [gi 12, gi 6, gi 2]]

      val offlineRes = checkAll [
        ("crt", fn () => crtOk),
        ("ff-nbirred", fn () => nbIrred5_3 = z 40),
        ("ff-dlog", fn () => dlogOk),
        ("ff-frob", fn () => frobOk),
        ("perm", fn () => permOk),
        ("subs", fn () => not (List.null subs)),
        ("pari-crt", fn () => PG.equal (P.lift pc [pariCrt], gi 379)),
        ("pari-ffnb", fn () => PG.equal (pariNb, gi 40)),
        ("pari-permtonum", fn () => PG.equal (P.permtonum pc [pariPerm], gi 42)),
        ("pari-permord", fn () => PG.equal (pariPermOrd, gz pOrd)),
        ("pari-permsgn", fn () => PG.equal (pariPermSgn, gi pSgn)),
        ("pari-subs", fn () => PG.equal (P.length pc [pariSubs], gi (List.length subs)))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|crt|" ^ PG.formatGen (pc, pariCrt) ^ "|Mod(379, 391)",
            "EQ|ffnb|" ^ PG.formatGen (pc, pariNb) ^ "|ffnbirred(5, 3)",
            "EQ|perm|" ^ PG.formatGen (pc, pariPerm) ^ "|numtoperm(5, 42)",
            "EQ|pord|" ^ PG.formatGen (pc, pariPermOrd) ^ "|permorder(numtoperm(5, 42))",
            "EQ|psgn|" ^ PG.formatGen (pc, pariPermSgn) ^ "|permsign(numtoperm(5, 42))",
            "EQ|subs|" ^ Int.toString (List.length subs) ^ "|#subgrouplist([12, 6, 2])"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case1", pariLines)

          val pyData = [
            Int.toString (List.length pCycs),
            intInfGp pOrd,
            intGp pSgn,
            String.concatWith "," (Vector.foldr (fn (x, acc) => Int.toString (x - 1) :: acc) [] (Perm.toImages p42))
          ]
          val pyScript = [
            "import sys",
            "from sympy.combinatorics import Permutation",
            "from sympy.ntheory.modular import crt",
            "lines = [l.strip() for l in open(sys.argv[1])]",
            "ncyc, ord_v, sgn_v = int(lines[0]), int(lines[1]), int(lines[2])",
            "imgs = [int(x) for x in lines[3].split(',')]",
            "p = Permutation(imgs)",
            "assert p.order() == ord_v",
            "assert p.signature() == sgn_v",
            "assert len(p.full_cyclic_form) == ncyc",
            "val, mod = crt([17, 23], [5, 11])",
            "assert val == 379 and mod == 391",
            "print('PY_OK SymPy Permutation + CRT')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case1", pyData, pyScript)
        in
          (pariOk andalso pyOk, pariMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "Zn CRT 379 mod 391, GF(125) dlog/Frobenius, Perm(5,42), AbelianGroup subgrouplist",
        [("pari", #pari (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     2. special-ball-ext-vs-pari-arb-mpmath
     ======================================================================== *)

  fun case2SpecialBallExt (c : ctx) : unit =
    let
      val name = "special-ball-ext-vs-pari-arb-mpmath"
      val pc = PG.withBitPrec (baseCtx c, 128)
      val prec = 160
      val half = RB.fromRational prec (q (1, 2))
      val x35 = RB.fromRational prec (q (7, 2))
      val x12 = RB.fromRational prec (q (6, 5))
      val x075 = RB.fromRational prec (q (3, 4))
      val x2 = RB.fromInt 2

      val gHalf = SB.gammaReal prec half
      val g35 = SB.gammaReal prec x35
      val z3 = SB.zetaReal prec (RB.fromInt 3)
      val z2 = SB.zetaReal prec x2
      val li3Half = SB.polylogReal prec (RB.fromInt 3, RB.fromRational prec (q (1, 2)))
      val j2_35 = SB.besselJReal prec (RB.fromInt 2, x35)
      val j0_2 = SB.besselJReal prec (RB.zero, x2)
      val ai12 = SB.airyAiReal prec x12
      val lw2 = SB.lambertWReal prec (0, x2)
      val erf1 = SB.erfReal prec RB.one
      val erfinv075 = SB.erfinv prec x075

      (* Compat Pari facade *)
      val pGamma = P.gamma pc [gq (7, 2)]
      val pZeta3 = P.zeta pc [gi 3]
      val pPolylog = P.polylog pc [gi 3, gq (1, 2)]
      val pBesselJ = P.besselj pc [gi 2, gq (7, 2)]
      val pLambertW = P.lambertw pc [gi 2]

      (* Tier 4 DLMF & Tier 5 identities *)
      val sqrtPi = RB.sqrt prec (RC.pi prec)
      val piSq6 = RB.divide prec (RB.sqr prec (RC.pi prec), RB.fromInt 6)
      val wCheck = RB.mul prec (lw2, RE.exp prec lw2)
      val erfBack = SB.erfReal prec erfinv075

      val offlineRes = checkAll [
        ("gamma-half", fn () => RB.overlaps (gHalf, sqrtPi)),
        ("zeta2", fn () => RB.overlaps (z2, piSq6)),
        ("lambertw-id", fn () => RB.overlaps (wCheck, x2)),
        ("erfinv-id", fn () => RB.overlaps (erfBack, x075)),
        ("zeta3-dlmf", fn () => realBallNearStr (z3, "1.202056903159594285399738161511449990765", "1e-30")),
        ("pari-gamma", fn () => genNearStr (pc, pGamma, rbDec (g35, 34), "1e-30")),
        ("pari-zeta3", fn () => genNearStr (pc, pZeta3, rbDec (z3, 34), "1e-30")),
        ("pari-polylog", fn () => genNearStr (pc, pPolylog, rbDec (li3Half, 34), "1e-28")),
        ("pari-besselj", fn () => genNearStr (pc, pBesselJ, rbDec (j2_35, 34), "1e-28")),
        ("pari-lambertw", fn () => genNearStr (pc, pLambertW, rbDec (lw2, 34), "1e-28"))
      ]

      fun runLive () =
        let
          val pariLines = [
            "NEAR|gamma|" ^ PG.formatGen (pc, pGamma) ^ "|gamma(7/2)|1e-30",
            "NEAR|zeta3|" ^ PG.formatGen (pc, pZeta3) ^ "|zeta(3)|1e-30",
            "NEAR|polylog|" ^ PG.formatGen (pc, pPolylog) ^ "|polylog(3, 0.5)|1e-28",
            "NEAR|besselj|" ^ PG.formatGen (pc, pBesselJ) ^ "|besselj(2, 7/2)|1e-28",
            "NEAR|lambertw|" ^ PG.formatGen (pc, pLambertW) ^ "|lambertw(2.0)|1e-28",
            "NEAR|airy|" ^ rbDec (ai12, 34) ^ "|airy(1.2)[1]|1e-28"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case2", pariLines)

          val flintLines = [
            "CA_SMOKE",
            "ARB|gamma|128|" ^ rbDec (g35, 36) ^ "|1e-30|3.5",
            "ARB|zeta|128|" ^ rbDec (z3, 36) ^ "|1e-30|3.0",
            "ARB|airy_ai|128|" ^ rbDec (ai12, 36) ^ "|1e-30|1.2",
            "ARB|bessel_j0|128|" ^ rbDec (j0_2, 36) ^ "|1e-30|2.0",
            "ARB|erf|128|" ^ rbDec (erf1, 36) ^ "|1e-30|1.0"
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case2", flintLines)

          val pyData = [
            "gamma35|" ^ rbDec (g35, 35),
            "zeta3|" ^ rbDec (z3, 35),
            "li3|" ^ rbDec (li3Half, 35),
            "j2|" ^ rbDec (j2_35, 35),
            "ai|" ^ rbDec (ai12, 35),
            "lw|" ^ rbDec (lw2, 35)
          ]
          val pyScript = [
            "import sys, mpmath as mp",
            "mp.mp.dps = 60",
            "d = dict(l.strip().split('|') for l in open(sys.argv[1]))",
            "assert abs(mp.mpf(d['gamma35']) - mp.gamma(mp.mpf('3.5'))) < mp.mpf('1e-30')",
            "assert abs(mp.mpf(d['zeta3']) - mp.zeta(3)) < mp.mpf('1e-30')",
            "assert abs(mp.mpf(d['li3']) - mp.polylog(3, mp.mpf('0.5'))) < mp.mpf('1e-30')",
            "assert abs(mp.mpf(d['j2']) - mp.besselj(2, mp.mpf('3.5'))) < mp.mpf('1e-30')",
            "assert abs(mp.mpf(d['ai']) - mp.airyai(mp.mpf('1.2'))) < mp.mpf('1e-30')",
            "assert abs(mp.mpf(d['lw']) - mp.lambertw(2)) < mp.mpf('1e-30')",
            "print('PY_OK mpmath special functions')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case2", pyData, pyScript)
        in
          (pariOk andalso flintOk andalso pyOk, pariMsg ^ " + " ^ flintMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "Gamma(1/2)=sqrt(pi), zeta(2)=pi^2/6, W(2)exp(W(2))=2, erf(erfinv(3/4))=3/4",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c)), ("mpmath", #mpmath (#oracles c))],
        runLive)
    end

  (* ========================================================================
     3. analysis-sums-intnum-vs-pari-mpmath
     ======================================================================== *)

  fun case3AnalysisSumsIntnum (c : ctx) : unit =
    let
      val name = "analysis-sums-intnum-vs-pari-mpmath"
      val pc = PG.withBitPrec (baseCtx c, 128)
      val prec = 128

      (* Typed BallAnalysis *)
      val gaussInt =
        BA.intNum prec (fn pr => fn zv => CE.exp pr (CB.neg (CB.sqr pr zv)),
                        BA.Finite RB.zero, BA.Finite RB.one, NONE)
      val cauchyRes =
        BA.intCirc prec (fn pr => fn zv => CB.divide pr (CE.exp pr zv, CB.powInt pr (zv, z 3)),
                         CB.zero, RB.one, NONE)
      val altLn2 =
        BA.sumAlt prec (fn pr => fn k =>
          let
            val sgn = if IntInf.rem (k, z 2) = z 1 then 1 else ~1
            val kf = CB.fromIntInf k
          in
            if sgn > 0 then CB.inv pr kf else CB.neg (CB.inv pr kf)
          end, z 1)
      val ratSum = BA.sumNumRat prec (Vector.fromList [q (1, 1)], Vector.fromList [q (0, 1), q (1, 1), q (1, 1)], z 1)
      val rootRes =
        BA.solveReal prec (fn pr => fn x =>
          RB.sub pr (RB.sub pr (RB.mul pr (x, RB.sqr pr x), x), RB.one),
          RB.one, RB.fromInt 2)

      (* Compat Pari facade *)
      val fnExpNegX2 = PG.GClosure (fn (cx, [x]) =>
        P.exp cx [P.eval cx [PG.GPol ("__t", Vector.fromList [gi 0, gi (~1)]), P.sqr cx [x]]]
        | _ => gi 0)
      val fnAlt = PG.GClosure (fn (_, [n]) =>
        let
          val k = case PG.toIntOpt n of SOME v => v | NONE => z 1
          val s = if IntInf.rem (k, z 2) = z 1 then z 1 else z (~1)
        in
          PG.GFrac (R.make (s, k))
        end | _ => gi 0)
      val pInt = P.intnum pc [gi 0, gi 1, fnExpNegX2]
      val pSumAlt = P.sumalt pc [gi 1, fnAlt]
      val pDeriv = P.derivnum pc [PG.GClosure (fn (cx, [x]) => P.exp cx [P.sqr cx [x]] | _ => gi 0), gi 1]
      val pSumRat = P.sumnumrat pc [PG.GRFrac ("x", gpol ("x", [gi 1]), gpol ("x", [gi 0, gi 1, gi 1])), gi 1]

      val refGauss = RB.mul prec (RB.divide prec (RB.sqrt prec (RC.pi prec), RB.fromInt 2), SB.erfReal prec RB.one)
      val ln2Ref = RC.ln2 prec
      val rVal = #value rootRes
      val polyAtRoot = RB.sub prec (RB.sub prec (RB.mul prec (rVal, RB.sqr prec rVal), rVal), RB.one)

      val offlineRes = checkAll [
        ("intnum", fn () => cbNear (#value gaussInt, CB.fromRealBall refGauss, "1e-26")),
        ("intcirc", fn () => cbNear (#value cauchyRes, CB.fromRational prec (q (1, 2)), "1e-24")),
        ("sumalt", fn () => cbNear (#value altLn2, CB.fromRealBall ln2Ref, "1e-24")),
        ("sumrat", fn () => cbNear (ratSum, CB.one, "1e-28")),
        ("solve-root", fn () => RB.containsZero polyAtRoot),
        ("pari-intnum", fn () => genNearStr (pc, pInt, rbDec (refGauss, 30), "1e-24")),
        ("pari-sumalt", fn () => genNearStr (pc, pSumAlt, rbDec (ln2Ref, 30), "1e-22")),
        ("pari-sumrat", fn () => genNearStr (pc, pSumRat, "1", "1e-25"))
      ]

      fun runLive () =
        let
          val pariLines = [
            "NEAR|intnum|" ^ PG.formatGen (pc, pInt) ^ "|intnum(x=0,1,exp(-x^2))|1e-24",
            "NEAR|sumalt|" ^ PG.formatGen (pc, pSumAlt) ^ "|sumalt(n=1,(-1)^(n-1)/n)|1e-22",
            "NEAR|sumrat|" ^ PG.formatGen (pc, pSumRat) ^ "|sumnumrat(1/(x^2+x),1)|1e-24",
            "NEAR|derivnum|" ^ PG.formatGen (pc, pDeriv) ^ "|derivnum(x=1,exp(x^2))|1e-24"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case3", pariLines)

          val pyData = [
            "int|" ^ rbDec (CB.re (#value gaussInt), 32),
            "sumalt|" ^ rbDec (CB.re (#value altLn2), 32),
            "deriv|" ^ PG.formatGen (pc, pDeriv),
            "root|" ^ rbDec (rVal, 32)
          ]
          val pyScript = [
            "import sys, mpmath as mp",
            "from scipy import integrate",
            "import math",
            "mp.mp.dps = 50",
            "d = dict(l.strip().split('|') for l in open(sys.argv[1]))",
            "assert abs(mp.mpf(d['int']) - mp.quad(lambda x: mp.exp(-x**2), [0, 1])) < mp.mpf('1e-24')",
            "sc_val, _ = integrate.quad(lambda x: math.exp(-x*x), 0.0, 1.0)",
            "assert abs(float(d['int']) - sc_val) < 1e-13",
            "assert abs(mp.mpf(d['sumalt']) - mp.log(2)) < mp.mpf('1e-22')",
            "assert abs(mp.mpf(d['deriv']) - 2*mp.e) < mp.mpf('1e-22')",
            "r = mp.mpf(d['root'])",
            "assert abs(r**3 - r - 1) < mp.mpf('1e-25')",
            "print('PY_OK mpmath+scipy intnum/sumalt/derivnum/solve')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case3", pyData, pyScript)
        in
          (pariOk andalso pyOk, pariMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "DE intnum, Cauchy intcirc=1/2, sumalt=ln2, sumnumrat=1, solve(x^3-x-1)",
        [("pari", #pari (#oracles c)), ("mpmath", #mpmath (#oracles c)), ("scipy", #scipy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     4. primes-aprcl-ecpp-vs-pari-flint-sympy
     ======================================================================== *)

  fun case4PrimesAprclEcpp (c : ctx) : unit =
    let
      val name = "primes-aprcl-ecpp-vs-pari-flint-sympy"
      val pc = baseCtx c
      val bigPrime = Option.valOf (IntInf.fromString "1000000000000000000000000000057")
      val carmichael = z 1729
      val pPow = z 2401 (* 7^4 *)
      val certOpt = Prime.provePrime bigPrime
      val certOk =
        case certOpt of
          SOME crt => Prime.verifyCert crt andalso Prime.certifiedPrime crt = bigPrime
        | NONE => false
      val p1000 = Prime.nthPrime 1000
      val pi100k = Prime.primePi (z 100000)

      val pariCert = P.primecert pc [gz bigPrime]
      val pariValid = P.primecertisvalid pc [pariCert]

      val offlineOk =
        Prime.isPrime bigPrime
        andalso not (Prime.isPrime carmichael)
        andalso not (Prime.isPseudoPrime carmichael)
        andalso (Prime.isPrimePower pPow = SOME (z 7, 4))
        andalso certOk
        andalso p1000 = z 7919
        andalso pi100k = z 9592
        andalso not (Prime.isRegularPrime (z 37))
        andalso Prime.isRegularPrime (z 31)
        andalso PG.equal (P.isprime pc [gz bigPrime], gi 1)
        andalso PG.equal (P.isprime pc [gi 1729], gi 0)
        andalso PG.equal (P.prime pc [gi 1000], gi 7919)
        andalso PG.equal (P.primepi pc [gi 100000], gi 9592)
        andalso PG.equal (pariValid, gi 1)

      fun runLive () =
        let
          val bp = intInfGp bigPrime
          val pariLines = [
            "EQ|isprime|" ^ PG.formatGen (pc, P.isprime pc [gz bigPrime]) ^ "|isprime(" ^ bp ^ ")",
            "EQ|carm|" ^ PG.formatGen (pc, P.isprime pc [gi 1729]) ^ "|isprime(1729)",
            "EQ|ppow|" ^ PG.formatGen (pc, P.isprimepower pc [gi 2401]) ^ "|isprimepower(2401)",
            "EQ|p1000|" ^ PG.formatGen (pc, P.prime pc [gi 1000]) ^ "|prime(1000)",
            "EQ|pi|" ^ PG.formatGen (pc, P.primepi pc [gi 100000]) ^ "|primepi(100000)",
            "EQ|reg37|" ^ PG.formatGen (pc, P.primeisregular pc [gi 37]) ^ "|primeisregular(37)",
            "EQ|reg31|" ^ PG.formatGen (pc, P.primeisregular pc [gi 31]) ^ "|primeisregular(31)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case4", pariLines)

          val flintLines = [
            "ISPRIME|" ^ bp ^ "|1",
            "ISPRIME|1729|0",
            "PRIMEPI|100000|9592"
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case4", flintLines)

          val pyData = [bp, intInfGp p1000, intInfGp pi100k]
          val pyScript = [
            "import sys, sympy, gmpy2",
            "bp, p1000, pi100k = [int(l.strip()) for l in open(sys.argv[1])]",
            "assert sympy.isprime(bp) and gmpy2.is_prime(bp)",
            "assert not sympy.isprime(1729)",
            "assert sympy.prime(1000) == p1000 == 7919",
            "assert sympy.primepi(100000) == pi100k == 9592",
            "print('PY_OK SymPy+gmpy2 primes')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case4", pyData, pyScript)
        in
          (pariOk andalso flintOk andalso pyOk, pariMsg ^ " + " ^ flintMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case4"),
        "ECPP cert verified on 31-digit prime, 1729 rejected, prime(1000)=7919, primepi(10^5)=9592",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c)), ("sympy", #sympy (#oracles c)), ("gmpy2", #gmpy2 (#oracles c))],
        runLive)
    end

  (* ========================================================================
     5. factorint-ecm-mpqs-vs-pari-flint-sympy
     ======================================================================== *)

  fun case5FactorInt (c : ctx) : unit =
    let
      val name = "factorint-ecm-mpqs-vs-pari-flint-sympy"
      val pc = baseCtx c
      val f6 = IntInf.+ (IntInf.pow (z 2, 64), z 1) (* 2^64 + 1 *)
      val semi = IntInf.* (z 1000000007, z 1000000009)
      val facF6 = FactorInt.factorIntProven f6
      val facSemi = FactorInt.factorIntProven semi
      val divs = FactorInt.divisors (z 360360)
      val ext = FactorInt.gcdExt (z 123456, z 789012)
      val hg = FactorInt.halfGcd (z 314159265, z 271828182)

      val pariFacF6 = P.factorint pc [gz f6]
      val pariFacSemi = P.factorint pc [gz semi]

      val offlineRes = checkAll [
        ("f6-back", fn () => FactorInt.factorBack facF6 = f6),
        ("semi-back", fn () => FactorInt.factorBack facSemi = semi),
        ("f6-primes", fn () => List.all (fn (p, _) => Prime.isPrime p) (#factors facF6)),
        ("semi-primes", fn () => List.all (fn (p, _) => Prime.isPrime p) (#factors facSemi)),
        ("f6-len", fn () => List.length (#factors facF6) = 2),
        ("semi-len", fn () => List.length (#factors facSemi) = 2),
        ("divs-192", fn () => Vector.length divs = 192),
        ("bezout", fn () => IntInf.+ (IntInf.* (#u ext, z 123456), IntInf.* (#v ext, z 789012)) = #g ext),
        ("halfgcd", fn () => IntInf.abs (IntInf.- (IntInf.* (#m00 hg, #m11 hg), IntInf.* (#m01 hg, #m10 hg))) = z 1),
        ("pari-f6", fn () => PG.equal (P.factorback pc [pariFacF6], gz f6)),
        ("pari-semi", fn () => PG.equal (P.factorback pc [pariFacSemi], gz semi))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|f6|" ^ PG.formatGen (pc, pariFacF6) ^ "|factorint(2^64 + 1)",
            "EQ|semi|" ^ PG.formatGen (pc, pariFacSemi) ^ "|factorint(" ^ intInfGp semi ^ ")",
            "EQ|divs|" ^ Int.toString (Vector.length divs) ^ "|#divisors(360360)",
            "EQ|gcd|" ^ intInfGp (#g ext) ^ "|gcd(123456, 789012)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case5", pariLines)

          val flintLines = [
            "FACTORINT|" ^ intInfGp f6 ^ "|" ^ intInfGp (FactorInt.factorBack facF6),
            "FACTORINT|" ^ intInfGp semi ^ "|" ^ intInfGp (FactorInt.factorBack facSemi)
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case5", flintLines)

          val pyData = [
            intInfGp f6,
            intInfGp semi,
            Int.toString (Vector.length divs),
            intInfGp (#g ext)
          ]
          val pyScript = [
            "import sys, sympy, math",
            "f6, semi, ndiv, g = [int(l.strip()) for l in open(sys.argv[1])]",
            "assert sorted(sympy.factorint(f6).keys()) == [274177, 67280421310721]",
            "assert sorted(sympy.factorint(semi).keys()) == [1000000007, 1000000009]",
            "assert len(sympy.divisors(360360)) == ndiv",
            "assert math.gcd(123456, 789012) == g",
            "print('PY_OK SymPy factorint/divisors/gcd')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case5", pyData, pyScript)
        in
          (pariOk andalso flintOk andalso pyOk, pariMsg ^ " + " ^ flintMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "factorint(2^64+1), MPQS semiprime, 192 divisors(360360), gcdExt/halfGcd",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     6. arithfn-znstar-conrey-vs-pari-flint
     ======================================================================== *)

  fun case6ArithFnZnStar (c : ctx) : unit =
    let
      val name = "arithfn-znstar-conrey-vs-pari-flint"
      val pc = baseCtx c
      val phiVal = ArithFn.eulerPhi (z 360360)
      val muVal = ArithFn.moebius (z 210)
      val sig1Val = ArithFn.sigma (z 360360, 1)
      val tau12 = ArithFn.ramanujanTau (z 12)
      val dedekind7_23 = ArithFn.sumDedekind (z 7, z 23)
      val hilb = ArithFn.hilbert (q (~1, 1), q (~1, 1), SOME (z 2))

      val zn60 = ZnStar.init (z 60)
      val zn15 = ZnStar.init (z 15)
      val chi2 = ZnStar.conreyChar (zn15, z 2)
      val cond2 = ZnStar.conreyConductor (zn15, z 2)
      val gauss2 = ZnStar.charGauss 128 (zn15, chi2, z 1)
      val dlogRes = ZnStar.dlog (z 17, z 2, z 29, NONE)
      val dlogOk =
        case dlogRes of
          SOME e => IntInf.rem (IntInf.pow (z 2, IntInf.toInt e), z 29) = z 17
        | NONE => false

      val pZn60 = P.znstar pc [gi 60, gi 1]
      val pTau12 = P.ramanujantau pc [gi 12]
      val pDed = P.sumdedekind pc [gi 7, gi 23]
      val pCond = P.znconreyconductor pc [P.znstar pc [gi 15, gi 1], gi 2]
      val pGauss = P.znchargauss pc [P.znstar pc [gi 15, gi 1], gi 2, gi 1]

      val offlineRes = checkAll [
        ("phi", fn () => phiVal = z 69120),
        ("mu", fn () => muVal = 1),
        ("hilb", fn () => hilb = ~1),
        ("cond2", fn () => cond2 = z 15),
        ("dlog", fn () => dlogOk),
        ("gauss-norm", fn () => rbNear (RB.sqr 128 (CB.abs 128 gauss2), RB.fromInt 15, "1e-25")),
        ("pari-tau12", fn () => PG.equal (pTau12, gz tau12)),
        ("pari-ded", fn () => PG.equal (pDed, PG.GFrac dedekind7_23)),
        ("pari-cond", fn () => PG.equal (pCond, gi 15)),
        ("pari-gauss", fn () => genNearStr (pc, pGauss, cbGp (gauss2, 30), "1e-24")),
        ("pari-zn60", fn () => PG.equal (P.m_cyc pc pZn60, PG.parseGen (pc, "[4, 2, 2]")))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|phi|" ^ intInfGp phiVal ^ "|eulerphi(360360)",
            "EQ|mu|" ^ intGp muVal ^ "|moebius(210)",
            "EQ|sig1|" ^ intInfGp sig1Val ^ "|sigma(360360, 1)",
            "EQ|tau12|" ^ intInfGp tau12 ^ "|ramanujantau(12)",
            "EQ|ded|" ^ ratGp dedekind7_23 ^ "|sumdedekind(7, 23)",
            "EQ|hilb|" ^ intGp hilb ^ "|hilbert(-1, -1, 2)",
            "EQ|zn60|" ^ PG.formatGen (pc, P.m_cyc pc pZn60) ^ "|znstar(60).cyc",
            "EQ|cond|" ^ intInfGp cond2 ^ "|znconreyconductor(znstar(15, 1), 2)",
            "NEAR|gauss|" ^ cbGp (gauss2, 30) ^ "|znchargauss(znstar(15, 1), 2)|1e-24"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case6", pariLines)

          val flintLines = [
            "ARITH|phi|360360|" ^ intInfGp phiVal,
            "ARITH|mu|210|" ^ intGp muVal,
            "ARITH|sigma1|360360|" ^ intInfGp sig1Val,
            "ARITH|tau|12|" ^ intInfGp tau12,
            "DIRCOND|15|2|15"
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case6", flintLines)
        in
          (pariOk andalso flintOk, pariMsg ^ " + " ^ flintMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "eulerphi/sigma/tau(12)/sumdedekind/hilbert, znstar(60), Conrey cond=15 & |gauss|^2=15",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c))],
        runLive)
    end

  (* ========================================================================
     7. comb-partitions-qfb-vs-pari-flint
     ======================================================================== *)

  fun case7CombPartitionsQfb (c : ctx) : unit =
    let
      val name = "comb-partitions-qfb-vs-pari-flint"
      val pc = baseCtx c
      val p200 = Comb.numbPart 200
      val parts7 = Comb.partitions Comb.unconstrainedPart 7
      val fib100 = Comb.fibonacci 100
      val s1 = Comb.stirling1 (10, 4)
      val s2 = Comb.stirling2 (10, 4)
      val b12 = Comb.bernFrac 12
      val e10 = Comb.eulerFrac 10

      val qf = Qfb.make (z 2, z 1, z 3) (* disc -23 *)
      val qfBig = Qfb.make (z 17, z 15, z 4) (* disc -47? 225 - 272 = -47 *)
      val (qfRed, mSl2) = Qfb.redSl2 qfBig
      val sl2Det = IntInf.- (IntInf.* (#u00 mSl2, #u11 mSl2), IntInf.* (#u01 mSl2, #u10 mSl2))
      val qfPow3 = Qfb.pow (qf, z 3)
      val h23 = Qfb.classNo (z ~23)
      val hw12 = Qfb.hurwitzClassNo (z 12)
      val corn = Qfb.cornacchia (z 1, z 1000003) (* 1000003 = 3 mod 4 -> NONE; use 1000033 = 1 mod 4 *)
      val corn1 = Qfb.cornacchia (z 1, z 1000033)
      val cornOk =
        (not (Option.isSome corn))
        andalso (case corn1 of SOME (x, y) => IntInf.+ (IntInf.* (x, x), IntInf.* (y, y)) = z 1000033 | NONE => false)

      val pNumb200 = P.numbpart pc [gi 200]
      val pQfbH23 = P.qfbclassno pc [gi ~23]
      val pQfbHw12 = P.qfbhclassno pc [gi 12]

      val offlineOk =
        List.length parts7 = 15
        andalso Comb.numbPart 7 = z 15
        andalso b12 = q (~691, 2730)
        andalso e10 = z ~50521
        andalso sl2Det = z 1
        andalso Qfb.disc qfRed = Qfb.disc qfBig
        andalso Qfb.coeffs qfPow3 = (z 1, z 1, z 6)
        andalso h23 = z 3
        andalso cornOk
        andalso PG.equal (pNumb200, gz p200)
        andalso PG.equal (pQfbH23, gi 3)
        andalso PG.equal (pQfbHw12, PG.GFrac hw12)

      fun runLive () =
        let
          val pariLines = [
            "EQ|p200|" ^ intInfGp p200 ^ "|numbpart(200)",
            "EQ|fib100|" ^ intInfGp fib100 ^ "|fibonacci(100)",
            "EQ|s1|" ^ intInfGp s1 ^ "|stirling(10, 4, 1)",
            "EQ|s2|" ^ intInfGp s2 ^ "|stirling(10, 4, 2)",
            "EQ|b12|" ^ ratGp b12 ^ "|bernfrac(12)",
            "EQ|e10|" ^ intInfGp e10 ^ "|eulerfrac(10)",
            "EQ|h23|" ^ intInfGp h23 ^ "|qfbclassno(-23)",
            "EQ|hw12|" ^ ratGp hw12 ^ "|qfbhclassno(12)",
            "TRUTH|corn|qfbcomp(Qfb(2,1,3), Qfb(2,1,3)) == qfbred(Qfb(4,5,3))"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case7", pariLines)

          val flintLines = [
            "ARITH|part|200|" ^ intInfGp p200,
            "ARITH|fib|100|" ^ intInfGp fib100,
            "BERN|12|" ^ intInfGp (R.num b12) ^ "|" ^ intInfGp (R.den b12),
            "STIRLING|1|10|4|" ^ intInfGp s1,
            "STIRLING|2|10|4|" ^ intInfGp s2
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case7", flintLines)
        in
          (pariOk andalso flintOk, pariMsg ^ " + " ^ flintMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case7"),
        "numbpart(200), B_12=-691/2730, E_10=-50521, Qfb SL2 red & Cornacchia",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c))],
        runLive)
    end

  (* ========================================================================
     8. poly-arith-ff-factor-vs-pari-flint-sympy
     ======================================================================== *)

  structure IntPolyF = PolyFn (structure R = MathAlg.IntRing)

  fun case8PolyArithFfFactor (c : ctx) : unit =
    let
      val name = "poly-arith-ff-factor-vs-pari-flint-sympy"
      val pc = baseCtx c
      val pa = IntPoly.fromCoeffs (Vector.fromList [z 1, z ~1, z 0, z 1]) (* x^3 - x + 1 *)
      val pb = IntPoly.fromCoeffs (Vector.fromList [z 2, z 1, z 1]) (* x^2 + x + 2 *)
      val resAB = IntPoly.resultant (pa, pb)
      val extAB = IntPoly.resultantExt (pa, pb)
      val discA = IntPoly.disc pa (* -23 *)
      val checkBez =
        IntPoly.add (IntPoly.mul (#u extAB, pa), IntPoly.mul (#v extAB, pb))
        = IntPoly.const resAB

      (* Static PolyFn check *)
      val pfnA = IntPolyF.fromCoeffs (Vector.fromList [z 1, z ~1, z 0, z 1])
      val pfnMul = IntPolyF.mul (pfnA, pfnA)
      val pfnOk = IntPolyF.degree pfnMul = 6

      (* Modular factorization over F_17 *)
      val p6 = IntPoly.fromCoeffs (Vector.fromList [z ~1, z 0, z 0, z 0, z 0, z 0, z 1]) (* x^6 - 1 *)
      val (_, modFacs) = PolyCtx.factorModPrime (z 17, p6)
      val p4 = IntPoly.fromCoeffs (Vector.fromList [z 1, z 0, z 0, z 0, z 1]) (* x^4 + 1 *)
      val modRoots17 = PolyCtx.rootsModPrime (z 17, p4)

      val pariModFac = P.factormod pc [PG.parseGen (pc, "x^6 - 1"), gi 17]
      val pariRoots17 = P.polrootsmod pc [PG.parseGen (pc, "x^4 + 1"), gi 17]

      val offlineRes = checkAll [
        ("bezout", fn () => checkBez),
        ("polyfn", fn () => pfnOk),
        ("disc", fn () => discA = z ~23),
        ("res", fn () => resAB = z 23),
        ("fmod-len", fn () => List.length modFacs = 4),
        ("rmod-len", fn () => List.length modRoots17 = 4),
        ("rmod-eval", fn () => List.all (fn r => IntInf.rem (IntInf.+ (IntInf.pow (r, 4), z 1), z 17) = z 0) modRoots17),
        ("pari-res", fn () => PG.equal (P.polresultant pc [PG.parseGen (pc, "x^3 - x + 1"), PG.parseGen (pc, "x^2 + x + 2")], gi 23)),
        ("pari-disc", fn () => PG.equal (P.poldisc pc [PG.parseGen (pc, "x^3 - x + 1")], gi ~23)),
        ("pari-fmod", fn () => PG.equal (P.matsize pc [pariModFac], PG.parseGen (pc, "[4, 2]"))),
        ("pari-rmod", fn () => PG.equal (P.length pc [pariRoots17], gi 4))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|res|" ^ intInfGp resAB ^ "|polresultant(x^3-x+1, x^2+x+2)",
            "EQ|disc|" ^ intInfGp discA ^ "|poldisc(x^3-x+1)",
            "EQ|fmod|" ^ PG.formatGen (pc, pariModFac) ^ "|factormod(x^6-1, 17)",
            "EQ|rmod|" ^ PG.formatGen (pc, pariRoots17) ^ "|polrootsmod(x^4+1, 17)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case8", pariLines)

          val flintLines = [
            "POLY|res|1,-1,0,1|2,1,1|" ^ intInfGp resAB,
            "POLY|disc|1,-1,0,1|" ^ intInfGp discA,
            "POLY|mod_factor_n|17|-1,0,0,0,0,0,1|4"
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case8", flintLines)

          val pyData = [intInfGp resAB, intInfGp discA, Int.toString (List.length modFacs)]
          val pyScript = [
            "import sys, sympy as sp",
            "x = sp.Symbol('x')",
            "res_v, disc_v, nfac = [int(l.strip()) for l in open(sys.argv[1])]",
            "a, b = x**3 - x + 1, x**2 + x + 2",
            "assert sp.resultant(a, b, x) == res_v",
            "assert sp.discriminant(a, x) == disc_v",
            "_, fl = sp.factor_list(x**6 - 1, modulus=17)",
            "assert len(fl) == nfac",
            "print('PY_OK SymPy resultant/discriminant/factormod')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case8", pyData, pyScript)
        in
          (pariOk andalso flintOk andalso pyOk, pariMsg ^ " + " ^ flintMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "resultantExt Bezout, disc(x^3-x+1)=-23, factormod(x^6-1,17), roots(x^4+1,17)",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     9. poly-zfactor-roots-special-vs-pari-flint
     ======================================================================== *)

  fun evalIntPolyC (p : IntPoly.t, zBall : CB.t, prec : int) : CB.t =
    let
      val cs = IntPoly.toCoeffs p
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = CB.fromIntInf (Vector.sub (cs, i))
            val acc' = CB.add prec (CB.mul prec (acc, zBall), ci)
          in
            go (i - 1, acc')
          end
    in
      go (Vector.length cs - 1, CB.zero)
    end

  fun polyCsv (p : IntPoly.t) : string =
    let
      val cs = IntPoly.toCoeffs p
    in
      String.concatWith "," (Vector.foldr (fn (c, acc) => intInfGp c :: acc) [] cs)
    end

  fun case9PolyZfactorRootsSpecial (c : ctx) : unit =
    let
      val name = "poly-zfactor-roots-special-vs-pari-flint"
      val pc = baseCtx c
      (* Swinnerton-Dyer-like / Sophie Germain + cyclotomic product *)
      val pFact = IntPoly.mul (IntPoly.fromCoeffs (Vector.fromList [z 4, z 0, z 0, z 0, z 1]), (* x^4 + 4 *)
                               IntPoly.fromCoeffs (Vector.fromList [z ~1, z 0, z 0, z 0, z 0, z 0, z 1])) (* x^6 - 1 *)
      val (cont, facs) = PolyFactor.factorIntPoly pFact
      val prodBack =
        List.foldl (fn ((fi, e), acc) => IntPoly.mul (acc, IntPoly.pow (fi, e)))
          (IntPoly.const cont) facs
      val allIrred = List.all (fn (fi, _) => PolyFactor.isIrreducibleInt fi) facs

      val pRoots = IntPoly.fromCoeffs (Vector.fromList [z 1, z ~5, z 0, z 0, z 0, z 1]) (* x^5 - 5x + 1 *)
      val rqRoots = RatPoly.fromIntPoly pRoots
      val nSturm = PolyFactor.sturmCount (rqRoots, NONE)
      val rRoots = PolyFactor.rootsReal 128 (rqRoots, NONE)
      val cRoots = PolyFactor.rootsComplex 128 rqRoots
      val rootsOk =
        nSturm = 3 andalso List.length rRoots = 3 andalso List.length cRoots = 5
        andalso List.all (fn (zb, _) => RB.le (CB.abs 128 (evalIntPolyC (pRoots, zb, 128)), Option.valOf (RB.fromString 128 "1e-25")) = RB.SurelyTrue) cRoots

      val phi12 = SpecialPoly.cyclo 12
      val hilb23 = SpecialPoly.hilbertClassPoly {disc = z ~23, inv = SpecialPoly.InvJ}
      val mod2 = SpecialPoly.modularPoly {
        level = 2,
        inv = SpecialPoly.InvJ,
        seadataHook = SOME (MathTables.seaHook (#dataCfg pc))
      }
      val cheb6 = SpecialPoly.chebyshev (6, 1)

      val offlineOk =
        prodBack = pFact andalso allIrred andalso List.length facs = 6
        andalso rootsOk
        andalso SpecialPoly.isCyclo phi12 = SOME 12
        andalso IntPoly.degree hilb23 = 3
        andalso Vector.length mod2 = 4
        andalso PG.equal (P.polcyclo pc [gi 12], PG.parseGen (pc, "x^4 - x^2 + 1"))
        andalso PG.equal (P.polclass pc [gi ~23], PG.parseGen (pc, "x^3 + 3491750*x^2 - 5151296875*x + 12771880859375"))
        andalso PG.equal (P.polsturm pc [PG.parseGen (pc, "x^5 - 5*x + 1")], gi 3)
        andalso PG.equal (P.polchebyshev pc [gi 6, gi 1], PG.parseGen (pc, "32*x^6 - 48*x^4 + 18*x^2 - 1"))

      fun runLive () =
        let
          val pariLines = [
            "EQ|fac|" ^ PG.formatGen (pc, P.factor pc [PG.parseGen (pc, "x^10 + 4*x^6 - x^4 - 4")]) ^ "|factor(x^10 + 4*x^6 - x^4 - 4)",
            "EQ|sturm|" ^ Int.toString nSturm ^ "|polsturm(x^5 - 5*x + 1)",
            "EQ|phi12|" ^ PG.formatGen (pc, P.polcyclo pc [gi 12]) ^ "|polcyclo(12)",
            "EQ|cheb6|" ^ PG.formatGen (pc, P.polchebyshev pc [gi 6, gi 1]) ^ "|polchebyshev(6, 1)",
            "EQ|h23|" ^ PG.formatGen (pc, P.polclass pc [gi ~23]) ^ "|polclass(-23)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case9", pariLines)

          val flintLines = [
            "POLY|factor_n|" ^ polyCsv pFact ^ "|6",
            "POLY|cyclo|12|" ^ polyCsv phi12,
            "POLY|hilbert_class|-23|" ^ polyCsv hilb23
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case9", flintLines)
        in
          (pariOk andalso flintOk, pariMsg ^ " + " ^ flintMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case9"),
        "factorIntPoly(6 irreds), polsturm=3 & 5 certified roots, polcyclo(12), polclass(-23)",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c))],
        runLive)
    end

  (* ========================================================================
     10. mpoly-rfrac-series-vs-pari-flint-sympy
     ======================================================================== *)

  fun case10MpolyRfracSeries (c : ctx) : unit =
    let
      val name = "mpoly-rfrac-series-vs-pari-flint-sympy"
      val pc = PG.withSeriesPrec (baseCtx c, 8)
      val zCtx = RingCtx.intRingCtx
      val qCtx = RingCtx.ratFieldCtx
      val qRing = #ring qCtx
      val spec = {vars = Vector.fromList ["x", "y", "z"]}

      (* Multivariate polynomial (x^2 - y^2) * (x + y*z + 1) *)
      val px = MPoly.var zCtx (spec, 0)
      val py = MPoly.var zCtx (spec, 1)
      val pz = MPoly.var zCtx (spec, 2)
      val oneM = MPoly.const zCtx (spec, z 1)
      val f1 = MPoly.sub zCtx (MPoly.mul zCtx (px, px), MPoly.mul zCtx (py, py))
      val f2 = MPoly.add zCtx (MPoly.add zCtx (px, MPoly.mul zCtx (py, pz)), oneM)
      val mp = MPoly.mul zCtx (f1, f2)
      val (mCont, mFacs) = MPoly.factorIntMPoly mp
      val mProd =
        List.foldl (fn ((fi, e), acc) =>
          let
            fun powM (_, 0, a) = a
              | powM (u, k, a) = powM (u, k - 1, MPoly.mul zCtx (a, u))
          in
            MPoly.mul zCtx (acc, powM (fi, e, oneM))
          end) (MPoly.const zCtx (spec, mCont)) mFacs

      (* Rational function & Taylor / Series reversion / Borel-Laplace *)
      val qPoly = fn cs => Vector.fromList (List.map (fn (n, d) => q (n, d)) cs)
      val rfNum = qPoly [(1, 1), (1, 1)] (* 1 + x *)
      val rfDen = qPoly [(1, 1), (~1, 1), (~1, 1)] (* 1 - x - x^2 *)
      val rf = RatFunc.make qCtx (rfNum, rfDen)
      val fibSer = PowerSeries.taylor qCtx (rf, 8)
      val xSer = PowerSeries.fromPoly qRing (qPoly [(0, 1), (1, 1), (1, 1), (2, 1)], 8)
      val revSer = PowerSeries.reverse qCtx xSer
      val compSer = PowerSeries.compose qCtx (xSer, revSer)
      val lapSer = PowerSeries.laplace qRing (PowerSeries.fromPoly qRing (qPoly [(1, 1), (1, 1), (1, 2), (1, 6)], 4))

      (* Compat Pari *)
      val pSerIn = PG.parseGen (pc, "x + x^2 + 2*x^3 + O(x^8)")
      val pSerRev = P.serreverse pc [pSerIn]
      val pRfrac = PG.GRFrac ("x", gpol ("x", [gi 1, gi 1]), gpol ("x", [gi 1, gi ~1, gi ~1]))
      val pTaylor = P.taylor pc [pRfrac, gs "x", gi 8]
      val pLap = P.serlaplace pc [PG.GSer ("x", 0, Vector.fromList [gi 1, gi 1, gq (1, 2), gq (1, 6)])]

      val offlineRes = checkAll [
        ("mpoly-prod", fn () => List.null (MPoly.toTerms (MPoly.sub zCtx (mProd, mp)))),
        ("mpoly-nfac", fn () => List.length mFacs = 3),
        ("taylor-6", fn () => PowerSeries.coeff qRing (fibSer, 6) = q (21, 1)),
        ("comp-1", fn () => PowerSeries.coeff qRing (compSer, 1) = q (1, 1)),
        ("comp-3", fn () => PowerSeries.coeff qRing (compSer, 3) = q (0, 1)),
        ("lap-3", fn () => PowerSeries.coeff qRing (lapSer, 3) = q (1, 1)),
        ("pari-taylor", fn () => PG.equal (P.polcoef pc [pTaylor, gi 6], gi 21)),
        ("pari-lap", fn () => PG.equal (P.polcoef pc [pLap, gi 3], gi 1)),
        ("pari-rev4", fn () => PG.equal (P.polcoef pc [pSerRev, gi 4], gi 5))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|tay|" ^ PG.formatGen (pc, pTaylor) ^ "|taylor((1+x)/(1-x-x^2), x, 8)",
            "EQ|rev|" ^ PG.formatGen (pc, pSerRev) ^ "|serreverse(x + x^2 + 2*x^3 + O(x^8))",
            "EQ|lap|" ^ PG.formatGen (pc, pLap) ^ "|serlaplace(1 + x + x^2/2 + x^3/6 + O(x^4))",
            "EQ|mfac|" ^ Int.toString (List.length mFacs) ^ "|matsize(factor((x^2-y^2)*(x+y*z+1)))[1]"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case10", pariLines)

          val pyData = [
            Int.toString (List.length mFacs),
            ratGp (PowerSeries.coeff qRing (revSer, 4)),
            ratGp (PowerSeries.coeff qRing (revSer, 5))
          ]
          val pyScript = [
            "import sys, sympy as sp",
            "from fractions import Fraction",
            "x, y, z = sp.symbols('x y z')",
            "nfac, c4_s, c5_s = [l.strip() for l in open(sys.argv[1])]",
            "_, fl = sp.factor_list((x**2 - y**2)*(x + y*z + 1))",
            "assert len(fl) == int(nfac)",
            "p = x + x**2 + 2*x**3",
            "inv = sp.Poly(sp.series(p, x, 0, 8).removeO(), x)",
            "# Verify reversion coefficients at x^4, x^5 via composition",
            "r = x - x**2 + 0*x**3 + sp.Rational(c4_s)*x**4 + sp.Rational(c5_s)*x**5",
            "comp = sp.expand(p.subs(x, r))",
            "assert sp.Poly(comp, x).nth(4) == 0 and sp.Poly(comp, x).nth(5) == 0",
            "print('PY_OK SymPy mpoly factor + series reversion')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case10", pyData, pyScript)
        in
          (pariOk andalso pyOk, pariMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "MPoly.factorIntMPoly (3 factors), RatFunc, PowerSeries reverse/compose/laplace/taylor",
        [("pari", #pari (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     11. padic-fields-factor-vs-pari-flint
     ======================================================================== *)

  fun case11PadicFieldsFactor (c : ctx) : unit =
    let
      val name = "padic-fields-factor-vs-pari-flint"
      val pc = baseCtx c
      val f5 = Padic.makeField (z 5)
      val t2 = Padic.teichmuller (f5, Padic.fromInt (f5, z 2, 6))
      val exp5 = Padic.exp (f5, Padic.fromInt (f5, z 5, 6))
      val logExp5 = Padic.log (f5, exp5)
      val sqM1 = Padic.sqrtOpt (f5, Padic.fromInt (f5, z ~1, 6))

      val pX2p1 = IntPoly.fromCoeffs (Vector.fromList [z 1, z 0, z 1]) (* x^2 + 1 *)
      val rPadic = PadicPoly.rootsPadic (f5, pX2p1, 6)
      val facPadic = PadicPoly.factorPadic (f5, pX2p1, 6)
      val np = PadicPoly.newtonPoly (IntPoly.fromCoeffs (Vector.fromList [z 25, z 5, z 0, z 1]), z 5)
      val ext3_2 = PadicPoly.padicFields (z 3, 2, true)

      val pTeich = P.teichmuller pc [PG.parseGen (pc, "2 + O(5^6)")]
      val pExp5 = P.exp pc [PG.parseGen (pc, "5 + O(5^7)")]
      val pRoots = P.polrootspadic pc [PG.parseGen (pc, "x^2 + 1"), gi 5, gi 6]
      val pFields = P.padicfields pc [gi 3, gi 2, gi 1]

      val offlineRes = checkAll [
        ("teich-pow4", fn () => Padic.pow (f5, t2, z 4) = Padic.fromInt (f5, z 1, 6)),
        ("log-exp5", fn () => logExp5 = Padic.fromInt (f5, z 5, 6)),
        ("sqrt-m1", fn () => Option.isSome sqM1),
        ("rpadic-2", fn () => List.length rPadic = 2),
        ("facpadic-2", fn () => List.length facPadic = 2),
        ("np", fn () => List.length np >= 1),
        ("fields-3-2", fn () => List.length ext3_2 = 3),
        ("pari-teich", fn () => PG.equal (P.lift pc [pTeich], gz (R.num (Padic.lift (f5, t2))))),
        ("pari-exp5", fn () => PG.equal (P.lift pc [pExp5], gz (R.num (Padic.lift (f5, exp5))))),
        ("pari-roots", fn () => PG.equal (P.length pc [pRoots], gi 2)),
        ("pari-fields", fn () => PG.equal (P.length pc [pFields], gi 3))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|teich|" ^ PG.formatGen (pc, pTeich) ^ "|teichmuller(2 + O(5^6))",
            "EQ|exp5|" ^ PG.formatGen (pc, pExp5) ^ "|exp(5 + O(5^7))",
            "EQ|roots|" ^ PG.formatGen (pc, pRoots) ^ "|polrootspadic(x^2 + 1, 5, 6)",
            "EQ|fields3_2|" ^ Int.toString (List.length ext3_2) ^ "|#padicfields(3, 2, 1)",
            "EQ|np|" ^ Int.toString (List.length np) ^ "|#newtonpoly(x^3 + 5*x + 25, 5)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case11", pariLines)

          val flintLines = [
            "PADIC|teich|5|6|2|" ^ intInfGp (R.num (Padic.lift (f5, t2))),
            "PADIC|exp|5|6|5|" ^ intInfGp (R.num (Padic.lift (f5, exp5))),
            "PADIC|sqrt|5|6|-1|" ^ intInfGp (R.num (Padic.lift (f5, Option.valOf sqM1)))
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case11", flintLines)
        in
          (pariOk andalso flintOk, pariMsg ^ " + " ^ flintMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "Q_5 Teichmuller/exp/log/sqrt, polrootspadic(x^2+1), newtonpoly, padicfields(3,2)=3",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c))],
        runLive)
    end

  (* ========================================================================
     12. linalg-hnf-snf-mod-vs-pari-flint-sympy
     ======================================================================== *)

  fun intMatRowsCsv (m : IntMat.t) : string =
    let
      val rows = IntMat.toRows m
    in
      String.concatWith "|"
        (Vector.foldr (fn (r, acc) =>
          Vector.foldr (fn (x, acc2) => intInfGp x :: acc2) acc r) [] rows)
    end

  fun case12LinalgHnfSnfMod (c : ctx) : unit =
    let
      val name = "linalg-hnf-snf-mod-vs-pari-flint-sympy"
      val pc = baseCtx c
      val mA = IntMat.fromRows (Vector.fromList [
        Vector.fromList [z 2, z 4, z 6],
        Vector.fromList [z 1, z 3, z 5],
        Vector.fromList [z 3, z 7, z 13]
      ])
      val detA = IntMat.det mA
      val adjA = IntMat.adjoint mA
      val permA = IntMat.permanent mA
      val {h, t} = IntMat.hnfWithTransform mA
      val {u = su, v = sv, d = sd} = IntMat.snfWithTransforms mA
      val cpA = IntMat.charPoly mA
      val detMod7 = MatCtx.detMod (mA, z 7)

      val pA = PG.parseGen (pc, "[2, 4, 6; 1, 3, 5; 3, 7, 13]")
      val pDet = P.matdet pc [pA]
      val pPerm = P.matpermanent pc [pA]
      val pHnf = P.mathnf pc [pA]
      val pSnf = P.matsnf pc [pA]

      val offlineOk =
        IntMat.mul (mA, adjA) = IntMat.scale (detA, IntMat.identity 3)
        andalso IntMat.mul (t, mA) = h
        andalso IntInf.abs (IntMat.det t) = z 1
        andalso IntMat.mul (IntMat.mul (su, mA), sv) = IntMat.diagonal sd
        andalso IntInf.abs (IntMat.det su) = z 1
        andalso IntInf.abs (IntMat.det sv) = z 1
        andalso IntInf.rem (detA, z 7) = detMod7
        andalso PG.equal (pDet, gz detA)
        andalso PG.equal (pPerm, gz permA)
        andalso PG.equal (pSnf, gv (List.rev (Vector.foldr (fn (x, acc) => gz x :: acc) [] sd)))
        andalso PG.equal (P.matdet pc [pHnf], gz (IntInf.abs detA))

      fun runLive () =
        let
          val pariLines = [
            "EQ|det|" ^ intInfGp detA ^ "|matdet([2,4,6;1,3,5;3,7,13])",
            "EQ|perm|" ^ intInfGp permA ^ "|matpermanent([2,4,6;1,3,5;3,7,13])",
            "EQ|hnf|" ^ PG.formatGen (pc, pHnf) ^ "|mathnf([2,4,6;1,3,5;3,7,13])",
            "EQ|snf|" ^ PG.formatGen (pc, pSnf) ^ "|matsnf([2,4,6;1,3,5;3,7,13])",
            "EQ|cp|" ^ PG.formatGen (pc, P.charpoly pc [pA]) ^ "|charpoly([2,4,6;1,3,5;3,7,13])"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case12", pariLines)

          val snfStr = String.concatWith "|" (Vector.foldr (fn (x, acc) => intInfGp x :: acc) [] sd)
          val flintLines = [
            "MAT|det|3|3|" ^ intMatRowsCsv mA ^ "|" ^ intInfGp detA,
            "MAT|snf|3|3|" ^ intMatRowsCsv mA ^ "|" ^ snfStr
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case12", flintLines)

          val pyData = [
            intInfGp detA,
            intInfGp permA,
            polyCsv cpA
          ]
          val pyScript = [
            "import sys, sympy as sp",
            "det_v, perm_v, cp_s = [l.strip() for l in open(sys.argv[1])]",
            "M = sp.Matrix([[2,4,6],[1,3,5],[3,7,13]])",
            "assert M.det() == int(det_v)",
            "assert M.per() == int(perm_v)",
            "x = sp.Symbol('x')",
            "cp_got = sum(int(c)*x**i for i, c in enumerate(cp_s.split(',')))",
            "assert sp.expand(M.charpoly(x).as_expr() - cp_got) == 0",
            "print('PY_OK SymPy det/permanent/charpoly')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case12", pyData, pyScript)
        in
          (pariOk andalso flintOk andalso pyOk, pariMsg ^ " + " ^ flintMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case12"),
        "IntMat det/permanent/HNF/SNF/adjoint/charpoly & detMod",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     13. lattice-lll-svp-auto-qfsolve-vs-pari-flint
     ======================================================================== *)

  fun case13LatticeLllQfsolve (c : ctx) : unit =
    let
      val name = "lattice-lll-svp-auto-qfsolve-vs-pari-flint"
      val pc = baseCtx c
      val lat = IntMat.fromRows (Vector.fromList [
        Vector.fromList [z 1, z 1, z 1],
        Vector.fromList [z ~1, z 0, z 2],
        Vector.fromList [z 3, z 5, z 6]
      ])
      val uLll = Lattice.lll {delta = q (3, 4), removeDeps = false} lat
      val redLat = IntMat.mul (uLll, lat)

      val a2Gram = IntMat.fromRows (Vector.fromList [
        Vector.fromList [z 2, z 1],
        Vector.fromList [z 1, z 2]
      ])
      val minA2 = Lattice.qfMinim {gram = a2Gram, boundOpt = SOME (z 2), maxVecsOpt = NONE}
      val repA2 = Lattice.qfRep {gram = a2Gram, bound = 4, oddOnly = false}
      val id3 = IntMat.identity 3
      val autZ3 = Lattice.qfAuto (id3, [])

      val gIso = IntMat.diagonal (Vector.fromList [z 1, z 1, z ~2])
      val solIso = QuadForm.solve gIso
      val isoOk =
        case solIso of
          QuadForm.Isotropic v =>
            let
              val x0 = Vector.sub (v, 0)
              val x1 = Vector.sub (v, 1)
              val x2 = Vector.sub (v, 2)
              val val0 = IntInf.- (IntInf.+ (IntInf.* (x0, x0), IntInf.* (x1, x1)), IntInf.* (z 2, IntInf.* (x2, x2)))
            in
              val0 = z 0 andalso (x0 <> z 0 orelse x1 <> z 0 orelse x2 <> z 0)
            end
        | QuadForm.LocalObstruction _ => false
      val gAniso = IntMat.diagonal (Vector.fromList [z 1, z 1, z 1])
      val anisoOk =
        case QuadForm.solve gAniso of
          QuadForm.LocalObstruction _ => true
        | QuadForm.Isotropic _ => false

      val pAutZ3 = P.qfauto pc [PG.parseGen (pc, "[1, 0, 0; 0, 1, 0; 0, 0, 1]")]
      val pMinimA2 = P.qfminim pc [PG.parseGen (pc, "[2, 1; 1, 2]"), gi 2]

      val offlineRes = checkAll [
        ("lll-det", fn () => IntInf.abs (IntMat.det uLll) = z 1),
        ("lll-latdet", fn () => IntInf.abs (IntMat.det redLat) = IntInf.abs (IntMat.det lat)),
        ("minim-a2", fn () => #count minA2 = z 6),
        ("auto-z3", fn () => #order autZ3 = z 48),
        ("iso", fn () => isoOk),
        ("aniso", fn () => anisoOk),
        ("pari-autz3", fn () => PG.equal (P.component pc [pAutZ3, gi 1], gi 48)),
        ("pari-mina2", fn () => PG.equal (P.component pc [pMinimA2, gi 1], gi 6))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|minA2|" ^ PG.formatGen (pc, P.component pc [pMinimA2, gi 1]) ^ "|qfminim([2,1;1,2], 2)[1]",
            "EQ|autZ3|" ^ PG.formatGen (pc, P.component pc [pAutZ3, gi 1]) ^ "|qfauto(matid(3))[1]",
            "EQ|repA2|" ^ PG.formatGen (pc, P.qfrep pc [PG.parseGen (pc, "[2,1;1,2]"), gi 4]) ^ "|Vec(qfrep([2,1;1,2], 4, 1))",
            "EQ|sign|" ^ PG.formatGen (pc, P.qfsign pc [PG.parseGen (pc, "[1, 0, 0; 0, 1, 0; 0, 0, -2]")]) ^ "|qfsign(matdiagonal([1,1,-2]))",
            "TRUTH|qfsol|s = qfsolve(matdiagonal([1,1,-2])); s~ * matdiagonal([1,1,-2]) * s == 0"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case13", pariLines)

          val flintLines = [
            "MAT|det|3|3|" ^ intMatRowsCsv uLll ^ "|" ^ intInfGp (IntMat.det uLll)
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case13", flintLines)
        in
          (pariOk andalso flintOk, pariMsg ^ " + " ^ flintMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "LLL unimodular, qfMinim(A2)=6, qfAuto(Z^3)=48, Simon qfsolve([1,1,-2]) & aniso([1,1,1])",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c))],
        runLive)
    end

  (* ========================================================================
     14. nf-ideal-polred-vs-pari-flint-sympy
     ======================================================================== *)

  fun case14NfIdealPolred (c : ctx) : unit =
    let
      val name = "nf-ideal-polred-vs-pari-flint-sympy"
      val pc = baseCtx c
      val p23 = IntPoly.fromCoeffs (Vector.fromList [z 23, z 0, z 1]) (* x^2 + 23 *)
      val nf23 = Nf.init {poly = p23, prec = 128, partialMaxOrder = false}
      val pr2 = Ideal.primeDec (nf23, z 2, NONE)
      val id1 = Ideal.fromPrime (nf23, List.nth (pr2, 0))
      val id2 = Ideal.fromPrime (nf23, List.nth (pr2, 1))
      val idMul = Ideal.mul (nf23, id1, id2)

      val pRedIn = IntPoly.fromCoeffs (Vector.fromList [z ~3, z 3, z ~3, z 1]) (* x^3 - 3x^2 + 3x - 3 *)
      val (pRedAbs, _) = Nf.polRedAbs pRedIn
      val pQuart = IntPoly.fromCoeffs (Vector.fromList [z 1, z 0, z 0, z 0, z 1]) (* x^4 + 1 *)
      val nfQ4 = Nf.init {poly = pQuart, prec = 128, partialMaxOrder = false}
      val subsQ4 = Nf.subfields (nfQ4, NONE)
      val conjQ4 = Nf.galoisConj nfQ4

      val pNf23 = P.nfinit pc [PG.parseGen (pc, "y^2 + 23")]
      val pPolRed = P.polredabs pc [PG.parseGen (pc, "x^3 - 3*x^2 + 3*x - 3")]
      val pSub = P.nfsubfields pc [PG.parseGen (pc, "x^4 + 1")]

      val offlineOk =
        Nf.fieldDisc nf23 = z ~23
        andalso Nf.certify nf23 = []
        andalso List.length pr2 = 2
        andalso Ideal.norm (nf23, idMul) = q (4, 1)
        andalso pRedAbs = IntPoly.fromCoeffs (Vector.fromList [z ~2, z 0, z 0, z 1]) (* x^3 - 2 *)
        andalso List.length subsQ4 = 5 (* Q, 3 quadratics, Q(zeta_8) *)
        andalso List.length conjQ4 = 4
        andalso PG.equal (P.m_disc pc pNf23, gi ~23)
        andalso PG.equal (P.nfcertify pc [pNf23], PG.parseGen (pc, "[]"))
        andalso PG.equal (pPolRed, PG.parseGen (pc, "x^3 - 2"))
        andalso PG.equal (P.length pc [pSub], gi 5)

      fun runLive () =
        let
          val pariLines = [
            "EQ|disc23|" ^ intInfGp (Nf.fieldDisc nf23) ^ "|nfdisc(x^2 + 23)",
            "EQ|discQ4|" ^ intInfGp (Nf.fieldDisc nfQ4) ^ "|nfdisc(x^4 + 1)",
            "EQ|redabs|" ^ PG.formatGen (pc, pPolRed) ^ "|polredabs(x^3 - 3*x^2 + 3*x - 3)",
            "EQ|subs|" ^ Int.toString (List.length subsQ4) ^ "|#nfsubfields(x^4 + 1)",
            "EQ|conj|" ^ Int.toString (List.length conjQ4) ^ "|#nfgaloisconj(nfinit(x^4 + 1))",
            "EQ|pdec|" ^ Int.toString (List.length pr2) ^ "|#idealprimedec(nfinit(y^2 + 23), 2)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case14", pariLines)

          val pDisc23 = IntInf.* (Nf.fieldDisc nf23, IntInf.* (Nf.index nf23, Nf.index nf23))
          val pDiscQ4 = IntInf.* (Nf.fieldDisc nfQ4, IntInf.* (Nf.index nfQ4, Nf.index nfQ4))
          val flintLines = [
            "POLY|disc|23,0,1|" ^ intInfGp pDisc23,
            "POLY|disc|1,0,0,0,1|" ^ intInfGp pDiscQ4
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case14", flintLines)

          val pyData = [intInfGp (Nf.fieldDisc nf23), intInfGp (Nf.fieldDisc nfQ4)]
          val pyScript = [
            "import sys, sympy as sp",
            "d23, dQ4 = [int(l.strip()) for l in open(sys.argv[1])]",
            "x = sp.Symbol('x')",
            "assert sp.polys.numberfields.round_two(sp.Poly(x**2 + 23, x))[1] == d23",
            "assert sp.polys.numberfields.round_two(sp.Poly(x**4 + 1, x))[1] == dQ4",
            "print('PY_OK SymPy round_two discriminant')"
          ]
          val (pyOk, pyMsg) = runPythonScript (c, "case14", pyData, pyScript)
        in
          (pariOk andalso flintOk andalso pyOk, pariMsg ^ " + " ^ flintMsg ^ " + " ^ pyMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case14"),
        "Nf.certify, Q(sqrt(-23)) disc=-23, polredabs(x^3-3x^2+3x-3)=x^3-2, nfsubfields(x^4+1)=5",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c)), ("sympy", #sympy (#oracles c))],
        runLive)
    end

  (* ========================================================================
     15. bnf-certify-quad-thue-vs-pari-lmfdb
     ======================================================================== *)

  fun case15BnfCertifyQuadThue (c : ctx) : unit =
    let
      val name = "bnf-certify-quad-thue-vs-pari-lmfdb"
      val pc = baseCtx c
      val b23 = Bnf.certify (Bnf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z 23, z 0, z 1]), prec = 128, tech = NONE})
      val cg23 = Bnf.classGroup b23
      val nf23 = Bnf.nf b23
      val pr2 = List.nth (Ideal.primeDec (nf23, z 2, NONE), 0)
      val id2 = Ideal.fromPrime (nf23, pr2)
      val id2_3 = Ideal.pow (nf23, id2, z 3)
      val ip1 = Bnf.isPrincipal (b23, id2)
      val ip3 = Bnf.isPrincipal (b23, id2_3)

      val b10 = Bnf.certify (Bnf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z ~10, z 0, z 1]), prec = 128, tech = NONE})
      val reg10 = Bnf.regulator b10
      val qcu = QuadField.classUnit 128 (z ~23)
      val qHilb = QuadField.hilbert (z ~23)
      val th = Thue.init {poly = IntPoly.fromCoeffs (Vector.fromList [z ~2, z 0, z 0, z 1]), unconditional = true}
      val thSols = Thue.solve (th, z 1, NONE)
      val thOk =
        not (List.null thSols)
        andalso List.all (fn (x, y) => IntInf.- (IntInf.pow (x, 3), IntInf.* (z 2, IntInf.pow (y, 3))) = z 1) thSols

      val pBnf23 = P.bnfinit pc [PG.parseGen (pc, "y^2 + 23")]
      val pCert23 = P.bnfcertify pc [pBnf23]
      val pThue = P.thue pc [P.thueinit pc [PG.parseGen (pc, "x^3 - 2")], gi 1]

      val offlineOk =
        Bnf.status b23 = MathError.Unconditional
        andalso AbelianGroup.order (#group cg23) = z 3
        andalso AbelianGroup.invariants (#group cg23) = [z 3]
        andalso not (Option.isSome (#generator ip1))
        andalso Option.isSome (#generator ip3)
        andalso realBallNearStr (reg10, "1.81844645923206682166", "1e-14")
        andalso AbelianGroup.order (#group qcu) = z 3
        andalso IntPoly.degree qHilb = 3
        andalso thOk
        andalso PG.equal (pCert23, gi 1)
        andalso PG.equal (pThue, PG.parseGen (pc, "[[-1, -1], [1, 0]]"))

      fun runLive () =
        let
          val pariLines = [
            "EQ|cl23|" ^ PG.formatGen (pc, P.m_cyc pc pBnf23) ^ "|bnfinit(y^2 + 23).cyc",
            "EQ|cert23|" ^ PG.formatGen (pc, pCert23) ^ "|bnfcertify(bnfinit(y^2 + 23))",
            "NEAR|reg10|" ^ rbDec (reg10, 28) ^ "|bnfinit(y^2 - 10).reg|1e-18",
            "EQ|qhilb|3|poldegree(quadhilbert(-23))",
            "EQ|thue|" ^ PG.formatGen (pc, pThue) ^ "|thue(thueinit(x^3 - 2), 1)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case15", pariLines)
        in
          (pariOk, pariMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case15"),
        "Unconditional Bnf.certify Q(sqrt(-23)) h=3, reg(sqrt(10)), quadhilbert(-23), thue(x^3-2,1)",
        [("pari", #pari (#oracles c))],
        runLive)
    end

  (* ========================================================================
     16. rnf-bnr-galois-gchar-vs-pari-lmfdb
     ======================================================================== *)

  fun case16RnfBnrGaloisGchar (c : ctx) : unit =
    let
      val name = "rnf-bnr-galois-gchar-vs-pari-lmfdb"
      val pc = baseCtx c
      val nfI = Nf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z 1, z 0, z 1]), prec = 128, partialMaxOrder = false}
      val nfICtx = Nf.fieldCtx nfI
      val rnfPoly = Vector.fromList [
        #neg (#ring nfICtx) (#fromInt (#ring nfICtx) (z 2)),
        Nf.zero nfI,
        Nf.one nfI
      ]
      val (rDiscIdl, rDiscElt) = Rnf.disc (nfI, rnfPoly)
      val rEq = Rnf.equation (nfI, rnfPoly)
      val rAb = Rnf.isAbelian (nfI, rnfPoly)

      val b23 = Bnf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z 23, z 0, z 1]), prec = 128, tech = NONE}
      val mod1 : Ideal.modulus = (Ideal.fromInt (Bnf.nf b23, z 1), Vector.fromList [])
      val bnr23 = Bnr.init (b23, mod1, true)
      val bnrNo = Bnr.classNo (b23, mod1, NONE)

      val pC5 = IntPoly.fromCoeffs (Vector.fromList [z 1, z 3, z ~3, z ~4, z 1, z 1])
      val gal5 = Option.valOf (Galois.init (pC5, NONE))
      val gal5Id = Galois.identify gal5
      val pgS3 = Galois.polGalois (SOME (MathTables.galHook (#dataCfg pc)), IntPoly.fromCoeffs (Vector.fromList [z ~2, z 0, z 0, z 1]))

      (* GChar on Q(i) *)
      val bnfI = Bnf.init {poly = IntPoly.fromCoeffs (Vector.fromList [z 1, z 0, z 1]), prec = 128, tech = NONE}
      val gcI = GChar.init 128 (bnfI, (Ideal.fromInt (Bnf.nf bnfI, z 1), Vector.fromList []))
      val chiI = GChar.algebraic (gcI, Vector.fromList [4, 0], [])
      val pr5 = List.nth (Ideal.primeDec (Bnf.nf bnfI, z 5, NONE), 0)
      val ev5 = GChar.eval 128 (gcI, chiI, Ideal.fromPrime (Bnf.nf bnfI, pr5))

      (* NfTables C3 *)
      val c3List = NfTables.nfList {
        groupName = "C3",
        discMin = z 1,
        discMax = z 1000,
        onlyReal = NONE,
        dataHook = SOME (MathTables.nfHook (#dataCfg pc))
      }

      (* Compat Pari *)
      val pNfI = P.nfinit pc [PG.parseGen (pc, "y^2 + 1")]
      val pRnfDisc = P.rnfdisc pc [pNfI, PG.parseGen (pc, "x^2 - 2")]
      val pBnrNo = P.bnrclassno pc [P.bnfinit pc [PG.parseGen (pc, "y^2 + 23")], gi 1]
      val pGal5 = P.galoisidentify pc [P.galoisinit pc [PG.parseGen (pc, "x^5 + x^4 - 4*x^3 - 3*x^2 + 3*x + 1")]]
      val pPolGal = P.polgalois pc [PG.parseGen (pc, "x^3 - 2")]
      val pC3 = P.nflist pc [gs "C3", gv [gi 1, gi 1000]]

      (* Optional galdata check when external PARI data is present *)
      val galDataOk =
        if MathData.hasPackage (#dataCfg pc, MathData.GalData) then
          let val pg8 = Galois.polGalois (SOME (MathTables.galHook (#dataCfg pc)), IntPoly.fromCoeffs (Vector.fromList [z ~2, z 0, z 0, z 0, z 0, z 0, z 0, z 0, z 1]))
          in #order pg8 = 16 end
        else true

      val offlineRes = checkAll [
        ("rnf-disc-norm", fn () => Ideal.norm (nfI, rDiscIdl) = q (16, 1)),
        ("rnf-eq-deg", fn () => IntPoly.degree (#absPoly rEq) = 4),
        ("rnf-ab", fn () => rAb),
        ("bnr-order", fn () => AbelianGroup.order (Bnr.group bnr23) = z 3),
        ("bnr-no", fn () => bnrNo = z 3),
        ("gal5", fn () => gal5Id = (5, 1)),
        ("pgs3", fn () => #name pgS3 = "S3" andalso #order pgS3 = 6),
        ("gchar-ev5", fn () => rbNear (CB.abs 128 ev5, RB.fromInt 25, "1e-12")),
        ("c3-len", fn () => List.length c3List = 5),
        ("galdata", fn () => galDataOk),
        ("pari-rnfdisc", fn () => PG.equal (pRnfDisc, PG.parseGen (pc, "[4, 2]"))),
        ("pari-bnrno", fn () => PG.equal (pBnrNo, gi 3)),
        ("pari-gal5", fn () => PG.equal (pGal5, PG.parseGen (pc, "[5, 1]"))),
        ("pari-polgal", fn () => PG.equal (pPolGal, PG.parseGen (pc, "[6, -1, 1, \"S3\"]"))),
        ("pari-c3", fn () => PG.equal (P.length pc [pC3], gi 5))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|rnfdisc|" ^ PG.formatGen (pc, pRnfDisc) ^ "|rnfdisc(nfinit(y^2+1), x^2-2)",
            "EQ|bnrno|" ^ PG.formatGen (pc, pBnrNo) ^ "|bnrclassno(bnfinit(y^2+23), 1)",
            "EQ|gal5|" ^ PG.formatGen (pc, pGal5) ^ "|galoisidentify(galoisinit(x^5+x^4-4*x^3-3*x^2+3*x+1))",
            "TRUTH|polgal|g = polgalois(x^3-2); [g[1], g[2], g[4]] == [6, -1, \"S3\"]",
            "EQ|polgal8|16|polgalois(x^8-2)[1]",
            "EQ|c3|" ^ Int.toString (List.length c3List) ^ "|#nflist(\"C3\", [1, 1000])",
            "NEAR|gchar|" ^ rbDec (CB.abs 128 ev5, 24) ^ "|abs(gchareval(gcharinit(bnfinit(y^2+1),1), gcharalgebraic(gcharinit(bnfinit(y^2+1),1), [[4,0]])[1], idealprimedec(nfinit(y^2+1),5)[1]))|1e-12"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case16", pariLines)
        in
          (pariOk, pariMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "Rnf.disc=[4,2], Bnr.classNo=3, Galois C5/S3/galdata(x^8-2), GChar |ev|=25, nflist(C3)=5",
        [("pari", #pari (#oracles c))],
        runLive)
    end

  (* ========================================================================
     17. csa-assoc-hasse-split-vs-pari-lmfdb
     ======================================================================== *)

  fun case17CsaAssocHasseSplit (c : ctx) : unit =
    let
      val name = "csa-assoc-hasse-split-vs-pari-lmfdb"
      val pc = baseCtx c
      (* AssocAlg Q[i] *)
      val mId = RatMat.identity 2
      val mI = RatMat.fromRows (Vector.fromList [
        Vector.fromList [q (0, 1), q (~1, 1)],
        Vector.fromList [q (1, 1), q (0, 1)]
      ])
      val alQi = AssocAlg.tableInit (Vector.fromList [mId, mI], NONE)
      val e12 = AssocAlg.fromCoords (Vector.fromList [q (1, 1), q (2, 1)])
      val inv12 = Option.valOf (AssocAlg.isInv (alQi, e12))

      (* CsAlg (-1, -1)_Q *)
      val nfQ = Nf.init {poly = IntPoly.x, prec = 96, partialMaxOrder = false}
      val m1 = Nf.fromCoords (Vector.fromList [q (~1, 1)])
      val p1 = Nf.fromCoords (Vector.fromList [q (1, 1)])
      val quat = CsAlg.initQuaternion {center = nfQ, a = m1, b = m1, maxOrder = true}
      val quatSplit = CsAlg.initQuaternion {center = nfQ, a = m1, b = p1, maxOrder = true}
      val pr2 = List.nth (Ideal.primeDec (nfQ, z 2, NONE), 0)
      val pr3 = List.nth (Ideal.primeDec (nfQ, z 3, NONE), 0)
      val h2 = CsAlg.hasse (quat, CsAlg.FinitePlace pr2)
      val h3 = CsAlg.hasse (quat, CsAlg.FinitePlace pr3)
      val hInf = CsAlg.hasse (quat, CsAlg.RealPlace 0)
      val ramPlaces = CsAlg.ramifiedPlaces quat

      val pNfQ = P.nfinit pc [PG.parseGen (pc, "y")]
      val pQuat = P.alginit pc [pNfQ, gv [gi ~1, gi ~1]]
      val pSplit = P.alginit pc [pNfQ, gv [gi ~1, gi 1]]

      val offlineOk =
        AssocAlg.dim alQi = 2
        andalso AssocAlg.isSimple alQi
        andalso AssocAlg.isDivision alQi
        andalso AssocAlg.isDivisionWithHook CsAlg.relQuatHook alQi
        andalso AssocAlg.mul (alQi, e12, inv12) = AssocAlg.fromCoords (Vector.fromList [q (1, 1), q (0, 1)])
        andalso CsAlg.degree quat = 2
        andalso CsAlg.disc quat = z ~64
        andalso CsAlg.index (quat, NONE) = 2
        andalso not (CsAlg.isSplit quat)
        andalso CsAlg.isSplit quatSplit
        andalso h2 = q (1, 2)
        andalso h3 = q (0, 1)
        andalso hInf = q (1, 2)
        andalso R.isInt (R.+ (h2, hInf))
        andalso List.length ramPlaces = 2
        andalso PG.equal (P.algdisc pc [pQuat], gi ~64)
        andalso PG.equal (P.algindex pc [pQuat], gi 2)
        andalso PG.equal (P.algissplit pc [pQuat], gi 0)
        andalso PG.equal (P.algissplit pc [pSplit], gi 1)

      fun runLive () =
        let
          val pariLines = [
            "EQ|deg|" ^ Int.toString (CsAlg.degree quat) ^ "|algdegree(alginit(nfinit(y),[-1,-1]))",
            "EQ|disc|" ^ intInfGp (CsAlg.disc quat) ^ "|algdisc(alginit(nfinit(y),[-1,-1]))",
            "EQ|idx|" ^ Int.toString (CsAlg.index (quat, NONE)) ^ "|algindex(alginit(nfinit(y),[-1,-1]))",
            "EQ|split0|0|algissplit(alginit(nfinit(y),[-1,-1]))",
            "EQ|split1|1|algissplit(alginit(nfinit(y),[-1,1]))",
            "EQ|hasse2|" ^ ratGp h2 ^ "|alghasse(alginit(nfinit(y),[-1,-1]), idealprimedec(nfinit(y),2)[1])",
            "EQ|ram|2|#algramifiedplaces(alginit(nfinit(y),[-1,-1]))"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case17", pariLines)
        in
          (pariOk, pariMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case17"),
        "AssocAlg Q[i], CsAlg (-1,-1)_Q disc=-64 index=2 hasse={2:1/2, oo:1/2} & (-1,1)_Q splits",
        [("pari", #pari (#oracles c))],
        runLive)
    end

  (* ========================================================================
     18. ell-tate-sea-bsd-heegner-2desc-vs-pari-cremona
     ======================================================================== *)

  fun case18EllTateSeaBsd (c : ctx) : unit =
    let
      val name = "ell-tate-sea-bsd-heegner-2desc-vs-pari-cremona"
      val pc = baseCtx c
      val w11 = {a1 = q (0, 1), a2 = q (~1, 1), a3 = q (1, 1), a4 = q (~10, 1), a6 = q (~20, 1)}
      val e11 = Ell.initQ {model = w11, prec = 128}
      val gred11 = Ell.globalRed e11
      val tors11 = Ell.torsQ e11
      val ap2 = Ell.ap (e11, z 2)
      val ap5 = Ell.ap (e11, z 5)
      val l1_11 = Ell.l1 128 (e11, 0)
      val bsd11 = Ell.bsd 128 e11

      (* Rank 1 curve 37a1 *)
      val w37 = {a1 = q (0, 1), a2 = q (0, 1), a3 = q (1, 1), a4 = q (~1, 1), a6 = q (0, 1)}
      val e37 = Ell.initQ {model = w37, prec = 128}
      val ar37 = Ell.analyticRank 128 (e37, NONE)
      val heeg37 = Ell.heegner 128 e37
      val rCtx37 = Ell.rankInit e37
      val rk37 = Ell.rank (rCtx37, 1, [])

      (* SEA over F_1009 *)
      val ff1009 = FiniteField.init (z 1009, 1)
      val eFf = Ell.initFf (ff1009, {
        a1 = FiniteField.zero ff1009,
        a2 = FiniteField.zero ff1009,
        a3 = FiniteField.zero ff1009,
        a4 = FiniteField.ofInt (ff1009, z 1),
        a6 = FiniteField.ofInt (ff1009, z 1)
      })
      val card1009 = Ell.cardFf (SOME (MathTables.seaHook (#dataCfg pc)), eFf)

      (* EllDb built-in + optional elldata *)
      val ellHook = SOME (MathTables.ellHook (#dataCfg pc))
      val db11 = EllDb.searchByName (ellHook, "11a1")
      val ellDataOk =
        if MathData.hasPackage (#dataCfg pc, MathData.EllData) then
          case EllDb.identify (ellHook, e37) of
            SOME (ent, _) => #name ent = "37a1"
          | NONE => false
        else true

      val pE11 = P.ellinit pc [gv [gi 0, gi ~1, gi 1, gi ~10, gi ~20]]
      val pE37 = P.ellinit pc [gv [gi 0, gi 0, gi 1, gi ~1, gi 0]]
      val pHeeg37 = P.ellheegner pc [pE37]
      val pL1 = P.ellL1 pc [pE11]
      val pCardFf = P.ellcard pc [P.ellinit pc [gv [PG.parseGen (pc, "Mod(0,1009)"), PG.parseGen (pc, "Mod(0,1009)"), PG.parseGen (pc, "Mod(0,1009)"), PG.parseGen (pc, "Mod(1,1009)"), PG.parseGen (pc, "Mod(1,1009)")]]]

      val offlineOk =
        #conductor gred11 = z 11
        andalso AbelianGroup.order (#group tors11) = z 5
        andalso ap2 = z ~2 andalso ap5 = z 1
        andalso realBallNearStr (#value l1_11, "0.25384186085591068433", "1e-12")
        andalso RB.isPositive bsd11
        andalso #rank (#value ar37) = 1
        andalso Ell.isOnCurveCtx RingCtx.ratFieldCtx (w37, heeg37)
        andalso (#lower rk37 <= 1 andalso 1 <= #upper rk37)
        andalso IntInf.> (card1009, z 900) andalso IntInf.< (card1009, z 1100)
        andalso not (List.null db11) andalso ellDataOk
        andalso PG.equal (P.ellap pc [pE11, gi 2], gi ~2)
        andalso PG.equal (P.ellisoncurve pc [pE37, pHeeg37], gi 1)
        andalso genNearStr (pc, pL1, "0.25384186085591068433", "1e-12")
        andalso PG.equal (pCardFf, gz card1009)

      fun runLive () =
        let
          val pariLines = [
            "EQ|cond11|11|ellglobalred(ellinit([0,-1,1,-10,-20]))[1]",
            "EQ|tors11|5|elltors(ellinit([0,-1,1,-10,-20]))[1]",
            "EQ|ap2|-2|ellap(ellinit([0,-1,1,-10,-20]), 2)",
            "NEAR|l1_11|" ^ rbDec (#value l1_11, 20) ^ "|ellL1(ellinit([0,-1,1,-10,-20]))|1e-12",
            "EQ|rk37|1|ellanalyticrank(ellinit([0,0,1,-1,0]))[1]",
            "TRUTH|heeg37|ellisoncurve(ellinit([0,0,1,-1,0]), " ^ PG.formatGen (pc, pHeeg37) ^ ")",
            "EQ|card1009|" ^ intInfGp card1009 ^ "|ellcard(ellinit([0,0,0,1,1]*Mod(1,1009)))",
            "EQ|ident37|\"37a1\"|ellidentify(ellinit([0,0,1,-1,0]))[1][1]"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case18", pariLines)
        in
          (pariOk, pariMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case18"),
        "11a1 Tate/tors/ap/BSD/L1, 37a1 rank=1/Heegner/2-descent, F_1009 ellcard, Cremona",
        [("pari", #pari (#oracles c))],
        runLive)
    end

  (* ========================================================================
     19. hyperell-genus2-modform-modsym-vs-pari-lmfdb
     ======================================================================== *)

  fun case19HyperellModformModsym (c : ctx) : unit =
    let
      val name = "hyperell-genus2-modform-modsym-vs-pari-lmfdb"
      val pc = PG.withBitPrec (baseCtx c, 96)
      val qPoly = fn cs => Vector.fromList (List.map (fn n => q (n, 1)) cs)
      val hC = {
        p = qPoly [0, 0, 0, 0, 1, 1], (* x^5 + x^4 *)
        q = qPoly [1, 1, 0, 1] (* x^3 + x + 1 *)
      }
      val g2Red = Hyperell.genus2Red (hC, NONE)
      val g2Ig = Hyperell.genus2Igusa hC
      val g2Cp3 = Hyperell.charPoly (hC, z 3)

      val z1 = ZnStar.init (z 1)
      val chiTriv = (z1, ZnStar.conreyChar (z1, z 1))
      val s12 = ModForm.init ({level = 1, weight = q (12, 1), nebentypus = chiTriv}, ModForm.NewCuspidal)
      val fDelta = ModForm.delta ()
      val dCoefs = ModForm.coefs (fDelta, 5, NONE)
      val petDelta = ModForm.petersson 96 (ModForm.symbol (s12, fDelta), ModForm.symbol (s12, fDelta))

      val ms11 = ModSym.init {level = 11, weight = 2, sign = 1}
      val msDim11 = ModSym.dim ms11
      val msH2 = ModSym.hecke (ms11, 2, NONE)
      val msH2Cp = RatMat.charPoly msH2

      val w11 = {a1 = q (0, 1), a2 = q (~1, 1), a3 = q (1, 1), a4 = q (~10, 1), a6 = q (~20, 1)}
      val e11 = Ell.initQ {model = w11, prec = 96}
      val pL11_3 = ModSym.ellPadicL (e11, z 3, 4, 0, NONE)

      (* Compat Pari *)
      val pHg2 = gv [PG.parseGen (pc, "x^5 + x^4"), PG.parseGen (pc, "x^3 + x + 1")]
      val pG2Cp3 = P.hyperellcharpoly pc [gv [PG.parseGen (pc, "Mod(1,3)*(x^5+x^4)"), PG.parseGen (pc, "Mod(1,3)*(x^3+x+1)")]]
      val pDelta = P.mfDelta pc []
      val pDeltaCoefs = P.mfcoefs pc [pDelta, gi 5, gi 1]
      val pMs11 = P.msinit pc [gi 11, gi 2, gi 1]
      val pMsH2 = P.mshecke pc [pMs11, gi 2]

      val offlineRes = checkAll [
        ("g2-cond", fn () => #conductor g2Red = z 169),
        ("g2-igusa", fn () => R.isInt (#j10 g2Ig)),
        ("g2-cp3", fn () => g2Cp3 = IntPoly.fromCoeffs (Vector.fromList [z 9, z 6, z 1, z 2, z 1])),
        ("mf-dim", fn () => ModForm.dim ({level = 1, weight = q (12, 1), nebentypus = chiTriv}, ModForm.NewCuspidal) = 1),
        ("delta-c2", fn () => RatPoly.coeff (Vector.sub (dCoefs, 2), 0) = q (~24, 1)),
        ("delta-c5", fn () => RatPoly.coeff (Vector.sub (dCoefs, 5), 0) = q (4830, 1)),
        ("delta-pet", fn () => realBallNearStr (CB.re petDelta, "1.0353620568043209e-6", "1e-14")),
        ("ms-dim", fn () => msDim11 = 2),
        ("ms-h2-c0-int", fn () => IntPoly.eval (#1 (RatPoly.clearDenom msH2Cp), z 0) = z ~6),
        ("ms-h2-c0", fn () => RatPoly.coeff (msH2Cp, 0) = q (~6, 1)),
        ("ms-h2-c1", fn () => RatPoly.coeff (msH2Cp, 1) = q (~1, 1)),
        ("padicL", fn () => Padic.lift (Padic.makeField (z 3), pL11_3) = q (554 mod 81, 1)),
        ("pari-g2red", fn () => PG.equal (P.component pc [P.genus2red pc [pHg2], gi 1], gi 169)),
        ("pari-g2cp3", fn () => PG.equal (pG2Cp3, PG.parseGen (pc, "x^4 + 2*x^3 + x^2 + 6*x + 9"))),
        ("pari-delta", fn () => PG.equal (pDeltaCoefs, PG.parseGen (pc, "[0, 1, -24, 252, -1472, 4830]"))),
        ("pari-msh2", fn () => PG.equal (P.charpoly pc [pMsH2], PG.parseGen (pc, "x^2 - x - 6")))
      ]

      fun runLive () =
        let
          val pariLines = [
            "EQ|g2cond|169|genus2red([x^5+x^4, x^3+x+1])[1]",
            "EQ|g2cp3|" ^ PG.formatGen (pc, pG2Cp3) ^ "|hyperellcharpoly([x^5+x^4, x^3+x+1]*Mod(1,3))",
            "EQ|mfdim|1|mfdim([1,12], 0)",
            "EQ|delta|" ^ PG.formatGen (pc, pDeltaCoefs) ^ "|mfcoefs(mfDelta(), 5, 1)",
            "NEAR|pet|" ^ rbDec (CB.re petDelta, 22) ^ "|mfpetersson(mfsymbol(mfinit([1,12],0), mfDelta()))|1e-14",
            "EQ|msdim|2|msdim(msinit(11, 2, 1))",
            "EQ|msh2|" ^ PG.formatGen (pc, P.charpoly pc [pMsH2]) ^ "|charpoly(mshecke(msinit(11, 2, 1), 2))",
            "EQ|padicL|Mod(554, 81)|Mod(lift(ellpadicL(ellinit([0,-1,1,-10,-20]), 3, 4)), 81)"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case19", pariLines)
        in
          (pariOk, pariMsg)
        end
    in
      finishCase (c, name, offlineRes,
        "Genus-2 Liu red N=169 & F_3 charpoly, Delta & Petersson, ModSym(11,2) T_2 & padicL",
        [("pari", #pari (#oracles c))],
        runLive)
    end

  (* ========================================================================
     20. lfun-hgm-compat-pari-plot-vs-pari-arb
     ======================================================================== *)

  fun sinGenFn (cx : PG.ctx) (g : PG.gen) : PG.gen =
    PG.GReal (RE.sin 64 (PG.toRealBall (cx, g)))

  fun case20LfunHgmPlot (c : ctx) : unit =
    let
      val name = "lfun-hgm-compat-pari-plot-vs-pari-arb"
      val pc = PG.withBitPrec (baseCtx c, 96)

      (* Typed LFun + LSeries *)
      val lz = LFun.riemannZeta ()
      val lzBox : LS.domain_box = {center = RB.fromRational 96 (q (1, 2)), halfWidth = RB.one, tMax = RB.fromInt 16, derivOrder = 0}
      val lzH = LS.init 96 (LFun.toSpec lz, lzBox)
      val z2Val = LS.eval 96 (lzH, CB.fromInt 2, 0)
      val zFeq = LS.checkFeq 96 (lzH, NONE)
      val zZeros = LS.zeros 96 (lzH, (RB.zero, RB.fromInt 16))

      val w11 = {a1 = q (0, 1), a2 = q (~1, 1), a3 = q (1, 1), a4 = q (~10, 1), a6 = q (~20, 1)}
      val e11 = Ell.initQ {model = w11, prec = 96}
      val l11 = LFun.fromEll e11
      val cond11 = LFun.conductor 96 (l11, SOME (z 10, z 15))

      (* Typed Hgm *)
      val h0 = Hgm.init ([2], [1])
      val hCoefs = Hgm.coefs (h0, q (2, 1), 5)
      val hEuler5 = Hgm.eulerFactor (h0, q (2, 1), z 5)
      val lHgm = Hgm.toLFun (h0, q (2, 1))
      val lHgmH = LS.init 96 (LFun.toSpec lHgm, {center = RB.one, halfWidth = RB.one, tMax = RB.fromInt 2, derivOrder = 0})
      val lHgm1 = LS.eval 96 (lHgmH, CB.one, 0)

      (* Compat Pari + PariGen round-trip *)
      val pLz = P.lfuninit pc [gi 1, gv [gq (1, 2), gi 1, gi 16]]
      val pLz2 = P.lfun pc [pLz, gi 2]
      val pH0 = P.hgminit pc [gv [gi 2], gv [gi 1]]
      val pHgmCoefs = P.hgmcoefs pc [pH0, gi 2, gi 5]
      val pHgmEf = P.hgmeulerfactor pc [pH0, gi 2, gi 5]
      val pLHgm1 = P.lfun pc [P.lfunhgm pc [pH0, gi 2], gi 1]

      val rtRound =
        List.all (fn expr =>
          let
            val g1 = PG.parseGen (pc, expr)
            val txt = PG.formatGen (pc, g1)
            val g2 = PG.parseGen (pc, txt)
          in
            PG.equal (g1, g2)
          end) ["-42", "22/7", "2 + 3*I", "x^3 - 2*x + 1", "[1, 2; 3, 4]"]

      (* Compat PariPlot across ASCII, SVG, PNG, PDF, PS *)
      val plotAscii = PP.plot pc (sinGenFn pc, gr 0.0, gr (2.0 * Math.pi), {ymin = NONE, ymax = NONE, width = 48, height = 14})
      val svgBytes = PP.plothexport pc (PP.FmtSvg, sinGenFn pc, gr 0.0, gr 6.283, 0, 48)
      val pngBytes = PP.plothexport pc (PP.FmtPng, sinGenFn pc, gr 0.0, gr 6.283, 0, 48)
      val pdfBytes = PP.plothexport pc (PP.FmtPdf, sinGenFn pc, gr 0.0, gr 6.283, 0, 48)
      val psBytes = PP.plothexport pc (PP.FmtPs, sinGenFn pc, gr 0.0, gr 6.283, 0, 48)
      val svgStr = Byte.bytesToString svgBytes
      val pdfStr = Byte.bytesToString pdfBytes
      val psStr = Byte.bytesToString psBytes
      val pngOk =
        Word8Vector.length pngBytes > 24
        andalso Word8.toInt (Word8Vector.sub (pngBytes, 0)) = 137
        andalso Word8.toInt (Word8Vector.sub (pngBytes, 1)) = 80
        andalso Word8.toInt (Word8Vector.sub (pngBytes, 2)) = 78
        andalso Word8.toInt (Word8Vector.sub (pngBytes, 3)) = 71

      val plotOk =
        String.size plotAscii > 40 andalso isAsciiOnly plotAscii
        andalso String.isSubstring "<svg" svgStr andalso String.isSubstring "</svg>" svgStr
        andalso pngOk
        andalso String.isPrefix "%PDF-" pdfStr andalso String.isSubstring "%%EOF" pdfStr
        andalso String.isPrefix "%!PS" psStr

      val zero1Opt = case #value zZeros of z1 :: _ => SOME z1 | [] => NONE
      val zero1Ok =
        case zero1Opt of
          SOME z1 => realBallNearStr (z1, "14.13472514173469379045725", "1e-10")
        | NONE => false

      val offlineOk =
        zFeq <= ~20
        andalso zero1Ok
        andalso cond11 = SOME (z 11)
        andalso Vector.sub (hCoefs, 2) = z ~1
        andalso hEuler5 = IntPoly.fromCoeffs (Vector.fromList [z 1, z 1])
        andalso realBallNearStr (CB.re (#value lHgm1), "0.623225240140230513", "1e-10")
        andalso realBallNearStr (CB.re (#value z2Val), "1.64493406684822643647", "1e-14")
        andalso rtRound andalso plotOk
        andalso genNearStr (pc, pLz2, "1.64493406684822643647", "1e-14")
        andalso PG.equal (pHgmCoefs, PG.parseGen (pc, "[1, 0, -1, 0, -1]"))
        andalso PG.equal (pHgmEf, PG.parseGen (pc, "x + 1"))
        andalso genNearStr (pc, pLHgm1, "0.623225240140230513", "1e-10")

      fun runLive () =
        let
          val z1Str = case zero1Opt of SOME z1 => rbDec (z1, 22) | NONE => "0"
          val pariLines = [
            "NEAR|zeta2|" ^ PG.formatGen (pc, pLz2) ^ "|lfun(1, 2)|1e-14",
            "NEAR|zero1|" ^ z1Str ^ "|lfunzeros(1, 16)[1]|1e-10",
            "EQ|cond11|11|lfunconductor(lfuncreate(ellinit([0,-1,1,-10,-20])), [10..15])[1]",
            "EQ|hgmcoefs|" ^ PG.formatGen (pc, pHgmCoefs) ^ "|hgmcoefs(hgminit([2],[1]), 2, 5)",
            "EQ|hgmeuler|" ^ PG.formatGen (pc, pHgmEf) ^ "|hgmeulerfactor(hgminit([2],[1]), 2, 5)",
            "NEAR|hgm1|" ^ PG.formatGen (pc, pLHgm1) ^ "|lfun(lfunhgm(hgminit([2],[1]), 2), 1)|1e-10"
          ]
          val (pariOk, pariMsg) = runPariBatch (c, "case20", pariLines)

          val flintLines = [
            "ZETA_ZERO1|96|" ^ z1Str ^ "|1e-10"
          ]
          val (flintOk, flintMsg) = runFlintBatch (c, "case20", flintLines)
        in
          (pariOk andalso flintOk, pariMsg ^ " + " ^ flintMsg)
        end
    in
      finishCase (c, name, (offlineOk, "case20"),
        "LFun zeta/zero1/feq/conductor=11, Hgm([2],[1];2), PariGen RT, PariPlot SVG/PNG/PDF/PS",
        [("pari", #pari (#oracles c)), ("flint", #flint (#oracles c))],
        runLive)
    end

  (* ---- CLI Entry Point ---- *)

  fun printOracleBanner (orcs : oracles) : unit =
    let
      fun show (nm : string, p : oracle_probe) =
        print ("  oracle " ^ nm ^ ": " ^ #version p ^ " [" ^ #note p ^ "]\n")
    in
      print "Oracles (5-tier differential conformance):\n";
      show ("Tier 1 PARI/GP 2.19.1", #pari orcs);
      show ("Tier 2 FLINT/Arb/Calcium", #flint orcs);
      show ("Tier 3 SymPy", #sympy orcs);
      show ("Tier 3 mpmath", #mpmath orcs);
      show ("Tier 3 gmpy2", #gmpy2 orcs);
      show ("Tier 3 NumPy/SciPy", #scipy orcs)
    end

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCliWith {defaultMaxPrint = 40} args
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref (#maxPrint opts)
      val helpRef : bool ref = ref false
      fun parse ([] : string list) : unit = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("--only" :: nm :: rest) = (onlyRef := SOME nm; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (arg :: rest) =
            if String.isPrefix "--only=" arg then
              (onlyRef := SOME (String.extract (arg, 7, NONE)); parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then
        print "Usage: bin/rune-external pariconf [--oracle-check|--no-oracle] [--list] [--only NAME] [--filter SUBSTR] [-v|--verbose] [--max-failures N]\n"
      else if #listOnly opts then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        (case !onlyRef of
           SOME nm =>
             if not (List.exists (fn x => x = nm) allCaseNames) then
               (print ("FAIL pariconf: unknown case '" ^ nm ^ "'\n");
                Posix.Process.exit 0w1)
             else ()
         | NONE => ());
      if !helpRef orelse #listOnly opts then ()
      else
        let
          val okExit =
            withTempDir "pariconf" (fn workDir =>
              let
                val orcs = if !oracleRef then probeAllOracles workDir else offlineOracles ()
                val () = if !oracleRef then printOracleBanner orcs else ()
                val tally = ConfHarness.newTally {suite = "pariconf", maxPrint = !maxPrintRef}
                val skipNRef = ref 0
                val totalNRef = ref 0
                val c : ctx = {
                  oracleEnabled = !oracleRef,
                  strictOracle = !strictOracleRef,
                  workDir = workDir,
                  oracles = orcs,
                  verbose = #verbose opts,
                  onlyName = !onlyRef,
                  opts = opts,
                  tally = tally,
                  skipN = skipNRef,
                  totalN = totalNRef
                }
                val runners : (string * (ctx -> unit)) list = [
                  ("algebra-zn-ff-perm", case1AlgebraZnFfPerm),
                  ("special-ball-ext-vs-pari-arb-mpmath", case2SpecialBallExt),
                  ("analysis-sums-intnum-vs-pari-mpmath", case3AnalysisSumsIntnum),
                  ("primes-aprcl-ecpp-vs-pari-flint-sympy", case4PrimesAprclEcpp),
                  ("factorint-ecm-mpqs-vs-pari-flint-sympy", case5FactorInt),
                  ("arithfn-znstar-conrey-vs-pari-flint", case6ArithFnZnStar),
                  ("comb-partitions-qfb-vs-pari-flint", case7CombPartitionsQfb),
                  ("poly-arith-ff-factor-vs-pari-flint-sympy", case8PolyArithFfFactor),
                  ("poly-zfactor-roots-special-vs-pari-flint", case9PolyZfactorRootsSpecial),
                  ("mpoly-rfrac-series-vs-pari-flint-sympy", case10MpolyRfracSeries),
                  ("padic-fields-factor-vs-pari-flint", case11PadicFieldsFactor),
                  ("linalg-hnf-snf-mod-vs-pari-flint-sympy", case12LinalgHnfSnfMod),
                  ("lattice-lll-svp-auto-qfsolve-vs-pari-flint", case13LatticeLllQfsolve),
                  ("nf-ideal-polred-vs-pari-flint-sympy", case14NfIdealPolred),
                  ("bnf-certify-quad-thue-vs-pari-lmfdb", case15BnfCertifyQuadThue),
                  ("rnf-bnr-galois-gchar-vs-pari-lmfdb", case16RnfBnrGaloisGchar),
                  ("csa-assoc-hasse-split-vs-pari-lmfdb", case17CsaAssocHasseSplit),
                  ("ell-tate-sea-bsd-heegner-2desc-vs-pari-cremona", case18EllTateSeaBsd),
                  ("hyperell-genus2-modform-modsym-vs-pari-lmfdb", case19HyperellModformModsym),
                  ("lfun-hgm-compat-pari-plot-vs-pari-arb", case20LfunHgmPlot)
                ]
                val () = List.app (fn (nm, f) => if wantCheck (c, nm) then f c else ()) runners
                val () =
                  if !strictOracleRef andalso !skipNRef > 0 then
                    ConfHarness.recordFail (tally, "strict-oracle", "skipped checks under --oracle-check")
                  else ()
                val () =
                  if !totalNRef = 0 then
                    ConfHarness.recordFail (tally, "pariconf", "no checks ran")
                  else ()
              in
                OS.Process.isSuccess (ConfHarness.finish tally)
              end)
        in
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
