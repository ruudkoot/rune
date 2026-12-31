/* runtime/register/jit/templates.c -- bin/runenative-templates: the
   macro-assembler's operations on values and objects (masm.h) that the
   native back end's items are made of (docs/plans/performance/ir-and-optimization.md,
   M13, R32), each run once against the SML backend of the assembler
   (asm_sml.h) with every register it touches marked as a parameter, and
   written as a function of lib/native/native_sequences.sml over the neutral
   level (NATIVE_ASM), with the layout's numbers in
   lib/native/native_layout.sml. So native code has the layout and the
   sequences the JIT has, without a copy by hand: after a change to the
   layout or to masm.c, `make templates` remakes both, and check-templates
   refuses stale ones.

   How a sequence is made: an operation is run with markers for its
   parameters -- a register printed as a hole ({r}), a label named
   ({slow}) -- and, for a numeric parameter (a field index, a count, a
   payload), run again with the parameter moved, so that every number of the
   text that moves with it is fitted as a linear expression of it (8 + 8 * n)
   and checked at a third point. A parameter the text does not depend on
   linearly stops the generator. */
#include "masm.h"
#include "native/native_offsets.h"
#include "native_layout.h"
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static Masm M;
#define A (&M.a)
static AsmLabel slow_label;

typedef struct { const char *name; int64_t at; } Param;
typedef void (*OpFn)(const int64_t *p);
typedef struct { const char *sml;   /* the function's name and parameters, e.g. "loadField (a, r, b, i)" */
                 OpFn fn; Param params[4]; int nparams;
                 int fixed;         /* 0: nothing reads it */
                 const char *marks; /* the registers it touches, each a parameter: "S0=x S1=y F0=f" (R_S0, R_S1, F_S0) */
                 const char *doc;   /* what it does, for the signature's comment */
               } Op;

static void die(const char *what) { fprintf(stderr, "runenative-templates: %s\n", what); exit(2); }

/* a captured run of an operation: its lines */
typedef struct { char **lines; int n; } Run;
/* the marks of an operation: "S0=x S1=y F0=f" */
static char mark_names[8][16];
static void apply_marks(const char *marks) {
    static const int sregs[7] = { R_S0, R_S1, R_S2, R_S3, R_S4, R_S5, R_S6 };
    sx_unmark(A);
    int k = 0;
    for (const char *p = marks; *p; ) {
        while (*p == ' ') p++;
        if (!*p) break;
        char kind = p[0];
        int ix = p[1] - '0';
        if (p[2] != '=' || ix < 0 || ix > 6 || (kind != 'S' && kind != 'F') || k == 8) die("a mark the generator cannot read");
        p += 3;
        int len = 0;
        while (p[len] && p[len] != ' ') len++;
        snprintf(mark_names[k], sizeof mark_names[k], "{%.*s}", len, p);
        if (kind == 'S') tx_reg(A, sregs[ix], mark_names[k]); else sx_freg(A, ix == 0 ? F_S0 : F_S1, mark_names[k]);
        k++;
        p += len;
    }
}
static Run run_op(const Op *op, const int64_t *p) {
    tx_clear(A);
    M.nfields = UINT32_MAX;
    apply_marks(op->marks);
    op->fn(p);
    if (A->failed) { for (int i = 0; i < A->n; i++) fprintf(stderr, "  %s\n", A->lines[i]); die("the SML backend could not say an operation"); }
    Run r;
    r.n = A->n;
    r.lines = calloc((size_t)r.n + 1, sizeof *r.lines);
    for (int i = 0; i < r.n; i++) { size_t len = strlen(A->lines[i]) + 1; r.lines[i] = malloc(len); memcpy(r.lines[i], A->lines[i], len); }
    return r;
}
static void free_run(Run *r) { for (int i = 0; i < r->n; i++) free(r->lines[i]); free(r->lines); }

/* tokens: text, or a number (a run of digits, with a sign when nothing alphanumeric precedes it) */
typedef struct { int isnum; int64_t num; const char *text; int len; } Tok;
static int tokenize(const char *s, Tok *t, int max) {
    int n = 0;
    const char *p = s;
    while (*p) {
        if (n == max) die("a line with too many tokens");
        int neg = p[0] == '-' && isdigit((unsigned char)p[1]) && (p == s || !isalnum((unsigned char)p[-1]));
        if (neg || isdigit((unsigned char)*p)) {
            const char *q = p + neg;
            int64_t v = 0;
            while (isdigit((unsigned char)*q)) { v = v * 10 + (*q - '0'); q++; }
            t[n].isnum = 1; t[n].num = neg ? -v : v; t[n].text = p; t[n].len = (int)(q - p); n++;
            p = q;
        } else {
            const char *q = p;
            while (*q) {
                if (*q == '{') { while (*q && *q != '}') q++; if (*q) q++; continue; }   /* a hole is text, digits and all */
                if (isdigit((unsigned char)*q) || (q[0] == '-' && isdigit((unsigned char)q[1]) && !isalnum((unsigned char)q[-1]))) break;
                q++;
            }
            t[n].isnum = 0; t[n].num = 0; t[n].text = p; t[n].len = (int)(q - p); n++;
            p = q;
        }
    }
    return n;
}

/* the SML of one line: pieces, literal text or an expression, adjacent
   literals merged; a hole {name} is a parameter */
static char pieces[64][256];
static int npieces, piece_islit[64];
static void piece_lit(const char *s, int len) {
    if (npieces && piece_islit[npieces - 1]) { strncat(pieces[npieces - 1], s, (size_t)len); return; }
    snprintf(pieces[npieces], 256, "%.*s", len, s);
    piece_islit[npieces++] = 1;
}
static void piece_expr(const char *e) { snprintf(pieces[npieces], 256, "%s", e); piece_islit[npieces++] = 0; }
static void text_pieces(const char *s, int len) {
    for (int i = 0; i < len; i++) {
        if (s[i] == '{') {
            int j = i + 1;
            while (j < len && s[j] != '}') j++;
            if (j == len) die("an unclosed hole");
            char name[32], e[64];
            snprintf(name, sizeof name, "%.*s", j - i - 1, s + i + 1);
            snprintf(e, sizeof e, "%s", name);
            piece_expr(e);
            i = j;
        } else piece_lit(s + i, 1);
    }
}
static void print_pieces(void) {
    for (int i = 0; i < npieces; i++) fputs(pieces[i], stdout);   /* code, side by side */
}

/* the template of an operation: its runs at the base point, at each
   parameter moved by one, and at every parameter moved by two, fitted */
static void template(const Op *op) {
    int64_t base[4], moved[4][4], check[4];
    for (int j = 0; j < op->nparams; j++) base[j] = op->params[j].at;
    Run r0 = run_op(op, base);
    Run rj[4];
    for (int j = 0; j < op->nparams; j++) {
        for (int k = 0; k < op->nparams; k++) moved[j][k] = base[k] + (j == k ? 1 : 0);
        rj[j] = run_op(op, moved[j]);
        if (rj[j].n != r0.n) die("an operation whose shape depends on a parameter");
    }
    for (int k = 0; k < op->nparams; k++) check[k] = base[k] + 2;
    Run rc = run_op(op, check);
    if (rc.n != r0.n) die("an operation whose shape depends on a parameter");
    printf("  fun %s =\n", op->sml);
    if (A->nlabels) {
        printf("    let\n");
        for (int l = 0; l < A->nlabels; l++) printf("      val l_%c = N.label a\n", 'a' + l);
        printf("    in\n");
    }
    printf("    (");
    if (r0.n == 0) printf("()");
    for (int i = 0; i < r0.n; i++) {
        Tok t0[64], tj[4][64], tc[64];
        int n0 = tokenize(r0.lines[i], t0, 64);
        for (int j = 0; j < op->nparams; j++) if (tokenize(rj[j].lines[i], tj[j], 64) != n0) die("a line whose tokens depend on a parameter");
        if (tokenize(rc.lines[i], tc, 64) != n0) die("a line whose tokens depend on a parameter");
        npieces = 0;
        for (int k = 0; k < n0; k++) {
            if (!t0[k].isnum) {
                if (t0[k].len != tc[k].len || memcmp(t0[k].text, tc[k].text, (size_t)t0[k].len) != 0) die("text that depends on a parameter");
                text_pieces(t0[k].text, t0[k].len);
                continue;
            }
            int64_t coeff[4], c = t0[k].num;
            int varies = 0;
            for (int j = 0; j < op->nparams; j++) { coeff[j] = tj[j][k].num - t0[k].num; c -= coeff[j] * base[j]; if (coeff[j]) varies = 1; }
            int64_t expect = c;
            for (int j = 0; j < op->nparams; j++) expect += coeff[j] * check[j];
            if (expect != tc[k].num) die("a number that is not linear in the parameters");
            /* a number is an int, or a whole's IntInf.int (movRI); one that
               moves is int arithmetic of the parameters, which a 31-bit int holds */
            if (!varies) {
                char lit[32];
                if (t0[k].num < 0) snprintf(lit, sizeof lit, "~%lld", -(long long)t0[k].num);
                else snprintf(lit, sizeof lit, "%lld", (long long)t0[k].num);
                piece_lit(lit, (int)strlen(lit));
                continue;
            }
            {
                char e[256], term[64];
                snprintf(e, sizeof e, "(%s%lld", c < 0 ? "~" : "", (long long)(c < 0 ? -c : c));
                for (int j = 0; j < op->nparams; j++) if (coeff[j]) {
                    if (coeff[j] == 1) snprintf(term, sizeof term, " + %s", op->params[j].name);
                    else snprintf(term, sizeof term, " + %s%lld * %s", coeff[j] < 0 ? "~" : "",
                                  (long long)(coeff[j] < 0 ? -coeff[j] : coeff[j]), op->params[j].name);
                    strncat(e, term, sizeof e - strlen(e) - 1);
                }
                strncat(e, ")", sizeof e - strlen(e) - 1);
                piece_expr(e);
                continue;
            }
        }
        if (i) fputs(";\n     ", stdout);
        print_pieces();
    }
    fputs(A->nlabels ? ")\n    end\n" : ")\n", stdout);
    free_run(&r0);
    for (int j = 0; j < op->nparams; j++) free_run(&rj[j]);
    free_run(&rc);
}

/* ---- the operations ---- */
/* Values are words (docs/plans/heap-layout.md, M4): an immediate is 2n+1,
   so the operations on ints, words and chars work on the words, in rax and
   rcx (R_S0, R_S1) as the JIT's tier 1 does, marked as parameters here; one
   that can meet a box, or make a number that has no immediate, takes the
   label of the slow path, where the primitive's own C does it. */
static void op_int_add(const int64_t *p) { (void)p; ms_int_arith(&M, MS_ADD, &slow_label); }
static void op_int_sub(const int64_t *p) { (void)p; ms_int_arith(&M, MS_SUB, &slow_label); }
static void op_int_mul(const int64_t *p) { (void)p; ms_int_arith(&M, MS_MUL, &slow_label); }
static void op_int_neg(const int64_t *p) { (void)p; ms_int_neg(&M, &slow_label); }
static void op_int_to_char(const int64_t *p) { (void)p; ms_int_to_char(&M, &slow_label); }
static void op_word_add(const int64_t *p) { (void)p; ms_word_arith(&M, MS_ADD, &slow_label); }
static void op_word_sub(const int64_t *p) { (void)p; ms_word_arith(&M, MS_SUB, &slow_label); }
static void op_word_mul(const int64_t *p) { (void)p; ms_word_arith(&M, MS_MUL, &slow_label); }
static void op_word_and(const int64_t *p) { (void)p; ms_word_arith(&M, MS_AND, &slow_label); }
static void op_word_or(const int64_t *p) { (void)p; ms_word_arith(&M, MS_OR, &slow_label); }
static void op_word_xor(const int64_t *p) { (void)p; ms_word_arith(&M, MS_XOR, &slow_label); }
static void op_word_not(const int64_t *p) { (void)p; ms_word_not(&M, &slow_label); }
static void op_word_to_int(const int64_t *p) { (void)p; ms_word_to_int(&M, 0, &slow_label); }
static void op_int_to_word(const int64_t *p) { (void)p; ms_int_to_word(&M, &slow_label); }
static void sx_alloc(const int64_t *p) { ms_alloc(&M, (int)p[0], (int)p[1], (uint32_t)p[2], &slow_label); }
static void sx_alloc_undo(const int64_t *p) { ms_alloc_undo(&M, (int)p[0], (uint32_t)p[1]); }
static void sx_store_field(const int64_t *p) { ms_store_field_reg(&M, R_S0, (uint32_t)p[0], R_S1); }
static void sx_set_field(const int64_t *p) { ms_set_field_reg(&M, R_S0, (uint32_t)p[0], R_S1, 0); }
static void sx_set_element(const int64_t *p) { (void)p; ms_set_element_reg(&M, R_S0, R_S1, R_S4, 0); }
static void sx_set_element_imm(const int64_t *p) { (void)p; ms_set_element_reg(&M, R_S0, R_S1, R_S4, 1); }
static void sx_element_address(const int64_t *p) { (void)p; ms_element_address(&M, R_S2, R_S0, R_S1); }
static void sx_exchange(const int64_t *p) { (void)p; ms_exchange_field_reg(&M, R_S1, R_S4, R_S5, 0); }
static void sx_exchange_imm(const int64_t *p) { (void)p; ms_exchange_field_reg(&M, R_S1, R_S4, R_S5, 1); }
static void sx_swap(const int64_t *p) { (void)p; ms_swap_field_reg(&M, R_S1, R_S4, R_S5, 0); }
static void sx_swap_imm(const int64_t *p) { (void)p; ms_swap_field_reg(&M, R_S1, R_S4, R_S5, 1); }
static void sx_fetch_add(const int64_t *p) { (void)p; ms_add_field(&M, R_S1, R_S3, R_S0, R_S2, &slow_label); }
static void sx_need_unmarked(const int64_t *p) { (void)p; ms_need_unmarked(&M, &slow_label); }
static void sx_log(const int64_t *p) { ms_log_reg(&M, R_S0, R_S1, (uint32_t)p[0], R_S2, R_S3, &slow_label); }
static void sx_load_field(const int64_t *p) { ms_load_field_bits(&M, R_S1, R_S0, (uint32_t)p[0]); }
static void sx_load_length(const int64_t *p) { (void)p; ms_load_length(&M, R_S1, R_S0, &slow_label); }
static void sx_load_contag(const int64_t *p) { (void)p; ms_load_contag(&M, R_S1, R_S0); }
static void sx_element(const int64_t *p) { (void)p; ms_element(&M, R_S0, R_S1); }
static void sx_string_byte(const int64_t *p) { (void)p; ms_string_byte(&M, R_S2, R_S0, R_S1); }
static void sx_load_element(const int64_t *p) { (void)p; ms_load_element(&M, R_S2, R_S0, R_S1); }
static void sx_check_index(const int64_t *p) { (void)p; ms_check_index(&M, R_S0, R_S1, R_S2, &slow_label); }
static void sx_tag_of_con(const int64_t *p) { (void)p; ms_tag_of_con_reg(&M, R_S0); }
static void sx_encode_real(const int64_t *p) { (void)p; ms_encode_real(&M, F_S0, &slow_label); }
static void sx_decode_real(const int64_t *p) { (void)p; ms_decode_real(&M, F_S0, NULL); }
static void sx_untag_int(const int64_t *p) { (void)p; ms_untag(&M, R_S0, T_INT); }
static void sx_untag_word(const int64_t *p) { (void)p; ms_untag(&M, R_S0, T_WORD); }

static const Op ops[] = {
    { "alloc (a, kind, contag, n, x, slow)", sx_alloc, {{"kind", 1}, {"contag", 3}, {"n", 2}}, 3, 0, "S0=x",
      "allocates an object of `n` fields into `x`, its header written|To `slow` where the nursery has no room, the allocation pointer moved on: the slow path takes it back. `n` is one or more." },
    { "allocUndo (a, kind, n)", sx_alloc_undo, {{"kind", 1}, {"n", 2}}, 2, 0, "",
      "takes back the room of an object of `n` fields that `alloc` went to its slow path with" },
    { "storeField (a, b, i, r)", sx_store_field, {{"i", 2}}, 1, 0, "S0=b S1=r",
      "fills field `i` of the fresh object in `b` with `r`" },
    { "setField (a, b, i, r, s, t, u)", sx_set_field, {{"i", 2}}, 1, 0, "S0=b S1=r S2=s S3=t S6=u",
      "stores `r` into field `i` of the object in `b`, through the barrier|`s`, `t` and `u` are clobbered." },
    { "setElement (a, b, ix, r, s, t, u)", sx_set_element, {{0,0}}, 0, 0, "S0=b S1=ix S4=r S2=s S3=t S6=u",
      "stores `r` into element `ix` of the array in `b`, through the barrier|`ix` is the index's payload; it, `s`, `t` and `u` are clobbered." },
    { "setElementImm (a, b, ix, r)", sx_set_element_imm, {{0,0}}, 0, 0, "S0=b S1=ix S4=r",
      "stores the immediate `r` into element `ix` of the array in `b`|`ix` is the index's payload, and clobbered; an immediate needs no barrier." },
    { "needUnmarked (a, slow)", sx_need_unmarked, {{0,0}}, 0, 0, "",
      "goes to `slow` where a store leaves what it overwrites for a collector: while a cycle marks, and always of several workers|There `log` comes before the store, or the store is the primitive's, in C." },
    { "log (a, b, at, i, s, t, slow)", sx_log, {{"i", 2}}, 1, 0, "S0=b S1=at S2=s S3=t",
      "keeps what field `i` at `at` of the object in `b` holds in the worker's log, before a store into it|Where `needUnmarked` has gone to its slow path. To `slow`, nothing kept, while a cycle marks and where the log is full: the store is then the primitive's, in C. `at` is `b`, or an element's address (`elementAddress`); `s` and `t` are clobbered, and `t` may be `at`." },
    { "elementAddress (a, r, b, ix)", sx_element_address, {{0,0}}, 0, 0, "S0=b S1=ix S2=r",
      "sets `r` to where element `ix` of the array in `b` is field 0|`ix` is the index's payload; `r` may be `ix`." },
    { "exchange (a, b, at, r, s, t, u)", sx_exchange, {{0,0}}, 0, 0, "S1=b S4=at S5=r S2=s S3=t S6=u",
      "exchanges `r` and field 0 at `at` of the object in `b`, through the barrier|In one step for every thread. `at` is `b`, or an element's address (`elementAddress`); `s`, `t` and `u` are clobbered." },
    { "exchangeImm (a, at, r)", sx_exchange_imm, {{0,0}}, 0, 0, "S4=at S5=r",
      "exchanges the immediate `r` and field 0 at `at`|As `exchange`; an immediate needs no barrier." },
    { "swap (a, b, at, c, r, s, t, u)", sx_swap, {{0,0}}, 0, 0, "S0=c S1=b S4=at S5=r S2=s S3=t S6=u",
      "stores `r` into field 0 at `at` of the object in `b` where it holds the word in `c`|In one step for every thread, through the barrier. Where the field holds another word, that is loaded into `c`; the flags say `Equal` where it stored. `at` is as for `exchange`, `c` the target's first scratch register; `s`, `t` and `u` are clobbered." },
    { "swapImm (a, at, c, r)", sx_swap_imm, {{0,0}}, 0, 0, "S0=c S4=at S5=r",
      "stores the immediate `r` into field 0 at `at` where it holds the word in `c`|As `swap`; an immediate needs no barrier." },
    { "fetchAdd (a, b, n, c, t, slow)", sx_fetch_add, {{0,0}}, 0, 0, "S0=c S1=b S2=t S3=n",
      "adds the int in `n` to field 0 of the object in `b`, and sets `c` to what the field held|In one step for every thread. To `slow`, nothing stored, on overflow and where the field holds no immediate; `c` is the target's first scratch register, and `t` is clobbered." },
    { "loadField (a, r, b, i)", sx_load_field, {{"i", 2}}, 1, 0, "S0=b S1=r",
      "loads field `i` of the object in `b` into `r`" },
    { "loadLength (a, r, b, slow)", sx_load_length, {{0,0}}, 0, 0, "S0=b S1=r",
      "loads the length of the array, vector or string in `b` into `r`: its elements, or its bytes|To `slow` where its header does not say it, the length being past what fits there (`LEN_ESCAPE`): the primitive's, in C." },
    { "loadContag (a, r, b)", sx_load_contag, {{0,0}}, 0, 0, "S0=b S1=r",
      "loads the constructor tag of the object in `b` into `r`" },
    { "element (a, b, ix)", sx_element, {{0,0}}, 0, 0, "S0=b S1=ix",
      "moves `b` on to element `ix` of the vector or array in `b`|The element is then field 0 of `b`; `ix` is the index's payload, and clobbered." },
    { "loadElement (a, r, b, ix)", sx_load_element, {{0,0}}, 0, 0, "S0=b S1=ix S2=r",
      "loads element `ix` of the vector or array in `b` into `r`|`ix` is the index's payload." },
    { "checkIndex (a, b, ix, t, slow)", sx_check_index, {{0,0}}, 0, 0, "S0=b S1=ix S2=t",
      "goes to `slow` where `ix` is no index of the object in `b`|`ix` is the index's payload, compared unsigned with the length; `t` is clobbered." },
    { "stringByte (a, r, b, ix)", sx_string_byte, {{0,0}}, 0, 0, "S0=b S1=ix S2=r",
      "loads byte `ix` of the string in `b` into `r`|`ix` is the index's payload; `b` is clobbered." },
    { "tagOfCon (a, r)", sx_tag_of_con, {{0,0}}, 0, 0, "S0=r",
      "makes `r` the tag of the constructor value in `r`" },
    { "intAdd (a, x, y, slow)", op_int_add, {{0,0}}, 0, 0, "S0=x S1=y",
      "adds the int in `y` to the int in `x`|To `slow` on overflow, `x` changed." },
    { "intSub (a, x, y, slow)", op_int_sub, {{0,0}}, 0, 0, "S0=x S1=y",
      "subtracts the int in `y` from the int in `x`|To `slow` on overflow, `x` changed." },
    { "intMul (a, x, y, slow)", op_int_mul, {{0,0}}, 0, 0, "S0=x S1=y",
      "multiplies the int in `x` by the int in `y`|To `slow` on overflow, `x` changed; `y` is clobbered." },
    { "intNeg (a, x, y, slow)", op_int_neg, {{0,0}}, 0, 0, "S0=x S1=y",
      "negates the int in `x`|To `slow` on overflow; `y` is clobbered." },
    { "intToChar (a, x, slow)", op_int_to_char, {{0,0}}, 0, 0, "S0=x",
      "goes to `slow` where the int in `x` is no char's code" },
    { "wordAdd (a, x, y, slow)", op_word_add, {{0,0}}, 0, 0, "S0=x S1=y",
      "adds the word in `y` to the word in `x`|Modulo the word's size; to `slow` where the sum has no immediate, in a VM whose words have 64 bits." },
    { "wordSub (a, x, y, slow)", op_word_sub, {{0,0}}, 0, 0, "S0=x S1=y",
      "subtracts the word in `y` from the word in `x`, modulo its size" },
    { "wordMul (a, x, y, slow)", op_word_mul, {{0,0}}, 0, 0, "S0=x S1=y",
      "multiplies the word in `x` by the word in `y`, modulo its size|`y` is clobbered." },
    { "wordAnd (a, x, y, slow)", op_word_and, {{0,0}}, 0, 0, "S0=x S1=y",
      "makes `x` the bits both words in `x` and `y` have" },
    { "wordOr (a, x, y, slow)", op_word_or, {{0,0}}, 0, 0, "S0=x S1=y",
      "makes `x` the bits either word in `x` or `y` has" },
    { "wordXor (a, x, y, slow)", op_word_xor, {{0,0}}, 0, 0, "S0=x S1=y",
      "makes `x` the bits in which the words in `x` and `y` differ" },
    { "wordNot (a, x, slow)", op_word_not, {{0,0}}, 0, 0, "S0=x",
      "complements the word in `x`" },
    { "wordToInt (a, x, slow)", op_word_to_int, {{0,0}}, 0, 0, "S0=x",
      "goes to `slow` where the word in `x` is past the largest int" },
    { "intToWord (a, x, slow)", op_int_to_word, {{0,0}}, 0, 0, "S0=x",
      "goes to `slow` where the int in `x` has no word of its bits" },
    { "untagInt (a, r)", sx_untag_int, {{0,0}}, 0, 0, "S0=r",
      "makes `r` the payload of the int whose word is in `r`" },
    { "untagWord (a, r)", sx_untag_word, {{0,0}}, 0, 0, "S0=r",
      "makes `r` the payload of the word whose word is in `r`" },
    { "encodeReal (a, r, f, t, slow)", sx_encode_real, {{0,0}}, 0, 0, "S2=r S3=t F0=f",
      "makes `r` the word of the real in `f`: an immediate, or zero's box|To `slow` where it needs a box made; `t` is clobbered." },
    { "decodeReal (a, f, r, t)", sx_decode_real, {{0,0}}, 0, 0, "S2=r S3=t F0=f",
      "makes `f` the real whose word is in `r`, an immediate or a box|`r` and `t` are clobbered." },
};

/* a parameter's type: the code sink, an int the numbers are fitted to, a
   register, an xmm register, or a label */
static const char *param_type(const Op *op, const char *name, int len) {
    if (len == 1 && name[0] == 'a') return "t";
    for (int j = 0; j < op->nparams; j++) if ((int)strlen(op->params[j].name) == len && strncmp(op->params[j].name, name, (size_t)len) == 0) return "int";
    for (const char *p = op->marks; *p; ) {
        while (*p == ' ') p++;
        if (!*p) break;
        char kind = p[0];
        p += 3;
        int l = 0;
        while (p[l] && p[l] != ' ') l++;
        if (l == len && strncmp(p, name, (size_t)len) == 0) return kind == 'S' ? "NativeAsm.reg" : "NativeAsm.freg";
        p += l;
    }
    return "NativeAsm.label";
}
static void print_sig_entry(const Op *op) {
    const char *open = strchr(op->sml, '(');
    int nlen = (int)(open - op->sml) - 1;
    const char *bar = strchr(op->doc, '|');
    if (bar) printf("  (* `%s` %.*s.\n\n     %s *)\n  val %.*s : ", op->sml, (int)(bar - op->doc), op->doc, bar + 1, nlen, op->sml);
    else printf("  (* `%s` %s. *)\n  val %.*s : ", op->sml, op->doc, nlen, op->sml);
    const char *p = open + 1;
    int first = 1;
    while (*p && *p != ')') {
        while (*p == ' ' || *p == ',') p++;
        int len = 0;
        while (p[len] && p[len] != ',' && p[len] != ')') len++;
        printf("%s%s", first ? "" : " * ", param_type(op, p, len));
        first = 0;
        p += len;
    }
    printf(" -> unit\n");
}

int main(int argc, char **argv) {
    ms_init(&M, 4096, 0, 0, NULL);
    M.alloc_reg = 1;   /* the allocation pointer in a register (R_BASEI), as compiled code keeps it */
    as_label_init(&slow_label); tx_label_name(&slow_label, "{slow}");
    const size_t nops = sizeof ops / sizeof ops[0];
    if (argc > 1 && strcmp(argv[1], "--signature") == 0) {
        printf("(* lib/native/native_sequences_sig.sml -- generated by bin/runenative-templates\n"
               "   (runtime/register/jit/templates.c) from the JIT's macro-assembler\n"
               "   (runtime/register/jit/masm.c): DO NOT EDIT; `make templates` after a change\n"
               "   to masm.c, and `make check-templates` refuses a stale file.\n"
               "   Area: Compiler and languages *)\n\n"
               "(* The runtime's sequences the native back end's items are made of, each\n"
               "   what the JIT's macro-assembler emits for it, over the neutral level\n"
               "   (`NativeAsm`), its registers parameters (docs/plans/performance/ir-and-optimization.md,\n"
               "   M13, R32). A register an operation reads, writes or clobbers is one of\n"
               "   its parameters: the item that uses it gives it a register of the\n"
               "   allocation, or a temporary for one it clobbers. *)\n"
               "signature NATIVE_SEQUENCES =\nsig\n"
               "  (* A code buffer: `NativeAsm.t` on x86-64, `NativeAsmA64.t` on AArch64. *)\n"
               "  type t\n\n");
        for (size_t i = 0; i < nops; i++) { if (i) printf("\n"); print_sig_entry(&ops[i]); }
        printf("end\n");
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--layout") == 0) {
        printf("(* lib/native/native_layout.sml -- generated by bin/runenative-templates\n"
               "   (runtime/register/jit/templates.c) from runtime/native/native_offsets.h and\n"
               "   runtime/register/jit/native_layout.h: DO NOT EDIT; `make templates` remakes it,\n"
               "   and `make check-templates` refuses a stale file.\n"
               "   Area: Compiler and languages *)\n\n"
               "(* The register VM's layout as the native back end's code names it: the\n"
               "   offsets of the VM's fields, the sizes and the numbers of the kinds, and\n"
               "   the key an image carries, which the runtime's loader compares with its\n"
               "   own (docs/plans/performance/ir-and-optimization.md, M13). *)\n"
               "signature NATIVE_LAYOUT =\nsig\n"
               "  (* `layoutKey` is the key of the layout below, which an image is made for. *)\n"
               "  val layoutKey : int\n"
               "\n  (* ---- The offsets and sizes of runtime/native/native_offsets.h ---- *)\n\n");
        /* each named as there, and documented by the C it is (a value past
           a 31-bit int is left out: no code names one) */
#define SIGN(name, value) if ((int64_t)(value) >= -(INT64_C(1) << 30) && (int64_t)(value) < (INT64_C(1) << 30)) \
        printf("  (* `%s` is `%s`. *)\n  val %s : int\n", name, #value, name);
        NATIVE_OFFSETS(SIGN)
        printf("\n  (* ---- The layout of runtime/register/jit/native_layout.h ---- *)\n\n");
        NATIVE_LAYOUT(SIGN)
#undef SIGN
        printf("end\n\nstructure NativeLayout : NATIVE_LAYOUT =\nstruct\n  val layoutKey = %u\n", (unsigned)native_layout_key());
#define DEF(name, value) if ((int64_t)(value) >= -(INT64_C(1) << 30) && (int64_t)(value) < (INT64_C(1) << 30)) \
        { int64_t v_ = (int64_t)(value); printf("  val %s = %s%lld\n", name, v_ < 0 ? "~" : "", (long long)(v_ < 0 ? -v_ : v_)); }
        NATIVE_OFFSETS(DEF)
        NATIVE_LAYOUT(DEF)
#undef DEF
        printf("end\n");
        return 0;
    }
    /* the sequences are the same over either target's neutral level, whose
       registers are their parameters: --aarch64 names AArch64's */
    const int a64 = argc > 1 && strcmp(argv[1], "--aarch64") == 0;
    printf("(* lib/native/native_sequences%s.sml -- generated by bin/runenative-templates\n"
           "   (runtime/register/jit/templates.c) from the JIT's macro-assembler\n"
           "   (runtime/register/jit/masm.c), against the SML backend of its assembler\n"
           "   (asm_sml.c): DO NOT EDIT; `make templates` after a change to masm.c, and\n"
           "   `make check-templates` refuses a stale file. Its numbers are the layout's\n"
           "   whose key is NativeLayout.layoutKey. *)\n"
           "structure NativeSequences%s : NATIVE_SEQUENCES where type t = NativeAsm%s.t =\n"
           "struct\n"
           "  structure N = NativeAsm%s\n"
           "  type t = N.t\n", a64 ? "_a64" : "", a64 ? "A64" : "", a64 ? "A64" : "", a64 ? "A64" : "");
    for (size_t i = 0; i < nops; i++) template(&ops[i]);
    printf("end\n");
    return 0;
}
