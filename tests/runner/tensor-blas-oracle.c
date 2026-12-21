/* Standalone Fortran 77 BLAS/LAPACK oracle driver for `bin/rune-external tensorconf`.
   Links directly against `-l:liblapack.so.3 -l:libblas.so.3 -lm` (or `-llapack -lblas -lm`)
   without requiring `<cblas.h>` or `<lapacke.h>` headers.

   All matrices in the stdin/stdout text protocol are in row-major C order;
   this driver converts row-major inputs to column-major Fortran buffers and
   converts outputs back to row-major at full `%.17g` IEEE-754 precision. */

#include <math.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    double re;
    double im;
} c128_t;

typedef struct {
    float re;
    float im;
} c64_t;

typedef int (*dgges_select_fn)(const double *alphar, const double *alphai, const double *beta);

/* Fortran 77 BLAS prototypes (gfortran hidden size_t string lengths at end) */
extern void dgemm_(const char *transa, const char *transb,
                   const int *m, const int *n, const int *k,
                   const double *alpha, const double *a, const int *lda,
                   const double *b, const int *ldb,
                   const double *beta, double *c, const int *ldc,
                   size_t transa_len, size_t transb_len);

extern void sgemm_(const char *transa, const char *transb,
                   const int *m, const int *n, const int *k,
                   const float *alpha, const float *a, const int *lda,
                   const float *b, const int *ldb,
                   const float *beta, float *c, const int *ldc,
                   size_t transa_len, size_t transb_len);

extern void zgemm_(const char *transa, const char *transb,
                   const int *m, const int *n, const int *k,
                   const c128_t *alpha, const c128_t *a, const int *lda,
                   const c128_t *b, const int *ldb,
                   const c128_t *beta, c128_t *c, const int *ldc,
                   size_t transa_len, size_t transb_len);

extern void cgemm_(const char *transa, const char *transb,
                   const int *m, const int *n, const int *k,
                   const c64_t *alpha, const c64_t *a, const int *lda,
                   const c64_t *b, const int *ldb,
                   const c64_t *beta, c64_t *c, const int *ldc,
                   size_t transa_len, size_t transb_len);

extern void dtrsm_(const char *side, const char *uplo, const char *transa, const char *diag,
                   const int *m, const int *n, const double *alpha,
                   const double *a, const int *lda,
                   double *b, const int *ldb,
                   size_t side_len, size_t uplo_len, size_t transa_len, size_t diag_len);

extern void dsyrk_(const char *uplo, const char *trans,
                   const int *n, const int *k,
                   const double *alpha, const double *a, const int *lda,
                   const double *beta, double *c, const int *ldc,
                   size_t uplo_len, size_t trans_len);

extern void zherk_(const char *uplo, const char *trans,
                   const int *n, const int *k,
                   const double *alpha, const c128_t *a, const int *lda,
                   const double *beta, c128_t *c, const int *ldc,
                   size_t uplo_len, size_t trans_len);

extern void dgemv_(const char *trans, const int *m, const int *n,
                   const double *alpha, const double *a, const int *lda,
                   const double *x, const int *incx,
                   const double *beta, double *y, const int *incy,
                   size_t trans_len);

/* Fortran 77 LAPACK prototypes */
extern void dgetrf_(const int *m, const int *n, double *a, const int *lda,
                    int *ipiv, int *info);

extern void dpotrf_(const char *uplo, const int *n, double *a, const int *lda,
                    int *info, size_t uplo_len);

extern void dgesvd_(const char *jobu, const char *jobvt,
                    const int *m, const int *n, double *a, const int *lda,
                    double *s, double *u, const int *ldu,
                    double *vt, const int *ldvt,
                    double *work, const int *lwork, int *info,
                    size_t jobu_len, size_t jobvt_len);

extern void dsyevd_(const char *jobz, const char *uplo,
                    const int *n, double *a, const int *lda,
                    double *w, double *work, const int *lwork,
                    int *iwork, const int *liwork, int *info,
                    size_t jobz_len, size_t uplo_len);

extern void dgeev_(const char *jobvl, const char *jobvr,
                   const int *n, double *a, const int *lda,
                   double *wr, double *wi,
                   double *vl, const int *ldvl,
                   double *vr, const int *ldvr,
                   double *work, const int *lwork, int *info,
                   size_t jobvl_len, size_t jobvr_len);

extern void dgges_(const char *jobvsl, const char *jobvsr, const char *sort,
                   dgges_select_fn selctg,
                   const int *n, double *a, const int *lda,
                   double *b, const int *ldb,
                   int *sdim, double *alphar, double *alphai, double *beta,
                   double *vsl, const int *ldvsl,
                   double *vsr, const int *ldvsr,
                   double *work, const int *lwork, int *bwork, int *info,
                   size_t jobvsl_len, size_t jobvsr_len, size_t sort_len);

extern void dggev_(const char *jobvl, const char *jobvr,
                   const int *n, double *a, const int *lda,
                   double *b, const int *ldb,
                   double *alphar, double *alphai, double *beta,
                   double *vl, const int *ldvl,
                   double *vr, const int *ldvr,
                   double *work, const int *lwork, int *info,
                   size_t jobvl_len, size_t jobvr_len);

static int dummy_select(const double *ar, const double *ai, const double *b) {
    (void)ar; (void)ai; (void)b;
    return 0;
}

static void *xmalloc(size_t bytes) {
    void *p = malloc(bytes == 0 ? 1 : bytes);
    if (!p) {
        fprintf(stderr, "tensor-blas-oracle: out of memory\n");
        exit(2);
    }
    return p;
}

static int read_f64_row_as_col(FILE *fp, int rows, int cols, double *col_out) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            double v = 0.0;
            if (fscanf(fp, "%lf", &v) != 1) return 0;
            col_out[(size_t)j * (size_t)rows + (size_t)i] = v;
        }
    }
    return 1;
}

static int read_f32_row_as_col(FILE *fp, int rows, int cols, float *col_out) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            double v = 0.0;
            if (fscanf(fp, "%lf", &v) != 1) return 0;
            col_out[(size_t)j * (size_t)rows + (size_t)i] = (float)v;
        }
    }
    return 1;
}

static int read_c128_row_as_col(FILE *fp, int rows, int cols, c128_t *col_out) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            double re = 0.0, im = 0.0;
            if (fscanf(fp, "%lf %lf", &re, &im) != 2) return 0;
            size_t idx = (size_t)j * (size_t)rows + (size_t)i;
            col_out[idx].re = re;
            col_out[idx].im = im;
        }
    }
    return 1;
}

static int read_c64_row_as_col(FILE *fp, int rows, int cols, c64_t *col_out) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            double re = 0.0, im = 0.0;
            if (fscanf(fp, "%lf %lf", &re, &im) != 2) return 0;
            size_t idx = (size_t)j * (size_t)rows + (size_t)i;
            col_out[idx].re = (float)re;
            col_out[idx].im = (float)im;
        }
    }
    return 1;
}

static void print_f64_col_as_row(const double *col_in, int rows, int cols) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            printf(" %.17g", col_in[(size_t)j * (size_t)rows + (size_t)i]);
        }
    }
}

static void print_f32_col_as_row(const float *col_in, int rows, int cols) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            printf(" %.9g", (double)col_in[(size_t)j * (size_t)rows + (size_t)i]);
        }
    }
}

static void print_c128_col_as_row(const c128_t *col_in, int rows, int cols) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            size_t idx = (size_t)j * (size_t)rows + (size_t)i;
            printf(" %.17g %.17g", col_in[idx].re, col_in[idx].im);
        }
    }
}

static void print_c64_col_as_row(const c64_t *col_in, int rows, int cols) {
    for (int i = 0; i < rows; i++) {
        for (int j = 0; j < cols; j++) {
            size_t idx = (size_t)j * (size_t)rows + (size_t)i;
            printf(" %.9g %.9g", (double)col_in[idx].re, (double)col_in[idx].im);
        }
    }
}

static void print_f64_vec(const double *v, int n) {
    for (int i = 0; i < n; i++) printf(" %.17g", v[i]);
}

static int max1(int x) { return x > 1 ? x : 1; }

static int handle_cmd(FILE *fp, const char *cmd) {
    if (strcmp(cmd, "dgemm") == 0) {
        char ta[8], tb[8];
        int m, n, k;
        double alpha, beta;
        if (fscanf(fp, "%7s %7s %d %d %d %lf %lf", ta, tb, &m, &n, &k, &alpha, &beta) != 7) return 0;
        int ra = (ta[0] == 'N' || ta[0] == 'n') ? m : k;
        int ca = (ta[0] == 'N' || ta[0] == 'n') ? k : m;
        int rb = (tb[0] == 'N' || tb[0] == 'n') ? k : n;
        int cb = (tb[0] == 'N' || tb[0] == 'n') ? n : k;
        double *a = xmalloc(sizeof(double) * (size_t)max1(ra * ca));
        double *b = xmalloc(sizeof(double) * (size_t)max1(rb * cb));
        double *c = xmalloc(sizeof(double) * (size_t)max1(m * n));
        if (!read_f64_row_as_col(fp, ra, ca, a) ||
            !read_f64_row_as_col(fp, rb, cb, b) ||
            !read_f64_row_as_col(fp, m, n, c)) {
            free(a); free(b); free(c); return 0;
        }
        int lda = max1(ra), ldb = max1(rb), ldc = max1(m);
        dgemm_(ta, tb, &m, &n, &k, &alpha, a, &lda, b, &ldb, &beta, c, &ldc, 1, 1);
        printf("OK");
        print_f64_col_as_row(c, m, n);
        printf("\n");
        free(a); free(b); free(c);
        return 1;
    }
    if (strcmp(cmd, "sgemm") == 0) {
        char ta[8], tb[8];
        int m, n, k;
        double alpha_d, beta_d;
        if (fscanf(fp, "%7s %7s %d %d %d %lf %lf", ta, tb, &m, &n, &k, &alpha_d, &beta_d) != 7) return 0;
        float alpha = (float)alpha_d, beta = (float)beta_d;
        int ra = (ta[0] == 'N' || ta[0] == 'n') ? m : k;
        int ca = (ta[0] == 'N' || ta[0] == 'n') ? k : m;
        int rb = (tb[0] == 'N' || tb[0] == 'n') ? k : n;
        int cb = (tb[0] == 'N' || tb[0] == 'n') ? n : k;
        float *a = xmalloc(sizeof(float) * (size_t)max1(ra * ca));
        float *b = xmalloc(sizeof(float) * (size_t)max1(rb * cb));
        float *c = xmalloc(sizeof(float) * (size_t)max1(m * n));
        if (!read_f32_row_as_col(fp, ra, ca, a) ||
            !read_f32_row_as_col(fp, rb, cb, b) ||
            !read_f32_row_as_col(fp, m, n, c)) {
            free(a); free(b); free(c); return 0;
        }
        int lda = max1(ra), ldb = max1(rb), ldc = max1(m);
        sgemm_(ta, tb, &m, &n, &k, &alpha, a, &lda, b, &ldb, &beta, c, &ldc, 1, 1);
        printf("OK");
        print_f32_col_as_row(c, m, n);
        printf("\n");
        free(a); free(b); free(c);
        return 1;
    }
    if (strcmp(cmd, "zgemm") == 0) {
        char ta[8], tb[8];
        int m, n, k;
        c128_t alpha, beta;
        if (fscanf(fp, "%7s %7s %d %d %d %lf %lf %lf %lf",
                   ta, tb, &m, &n, &k, &alpha.re, &alpha.im, &beta.re, &beta.im) != 9) return 0;
        int ra = (ta[0] == 'N' || ta[0] == 'n') ? m : k;
        int ca = (ta[0] == 'N' || ta[0] == 'n') ? k : m;
        int rb = (tb[0] == 'N' || tb[0] == 'n') ? k : n;
        int cb = (tb[0] == 'N' || tb[0] == 'n') ? n : k;
        c128_t *a = xmalloc(sizeof(c128_t) * (size_t)max1(ra * ca));
        c128_t *b = xmalloc(sizeof(c128_t) * (size_t)max1(rb * cb));
        c128_t *c = xmalloc(sizeof(c128_t) * (size_t)max1(m * n));
        if (!read_c128_row_as_col(fp, ra, ca, a) ||
            !read_c128_row_as_col(fp, rb, cb, b) ||
            !read_c128_row_as_col(fp, m, n, c)) {
            free(a); free(b); free(c); return 0;
        }
        int lda = max1(ra), ldb = max1(rb), ldc = max1(m);
        zgemm_(ta, tb, &m, &n, &k, &alpha, a, &lda, b, &ldb, &beta, c, &ldc, 1, 1);
        printf("OK");
        print_c128_col_as_row(c, m, n);
        printf("\n");
        free(a); free(b); free(c);
        return 1;
    }
    if (strcmp(cmd, "cgemm") == 0) {
        char ta[8], tb[8];
        int m, n, k;
        double ar, ai, br, bi;
        if (fscanf(fp, "%7s %7s %d %d %d %lf %lf %lf %lf",
                   ta, tb, &m, &n, &k, &ar, &ai, &br, &bi) != 9) return 0;
        c64_t alpha = {(float)ar, (float)ai};
        c64_t beta = {(float)br, (float)bi};
        int ra = (ta[0] == 'N' || ta[0] == 'n') ? m : k;
        int ca = (ta[0] == 'N' || ta[0] == 'n') ? k : m;
        int rb = (tb[0] == 'N' || tb[0] == 'n') ? k : n;
        int cb = (tb[0] == 'N' || tb[0] == 'n') ? n : k;
        c64_t *a = xmalloc(sizeof(c64_t) * (size_t)max1(ra * ca));
        c64_t *b = xmalloc(sizeof(c64_t) * (size_t)max1(rb * cb));
        c64_t *c = xmalloc(sizeof(c64_t) * (size_t)max1(m * n));
        if (!read_c64_row_as_col(fp, ra, ca, a) ||
            !read_c64_row_as_col(fp, rb, cb, b) ||
            !read_c64_row_as_col(fp, m, n, c)) {
            free(a); free(b); free(c); return 0;
        }
        int lda = max1(ra), ldb = max1(rb), ldc = max1(m);
        cgemm_(ta, tb, &m, &n, &k, &alpha, a, &lda, b, &ldb, &beta, c, &ldc, 1, 1);
        printf("OK");
        print_c64_col_as_row(c, m, n);
        printf("\n");
        free(a); free(b); free(c);
        return 1;
    }
    if (strcmp(cmd, "dtrsm") == 0) {
        char side[8], uplo[8], transa[8], diag[8];
        int m, n;
        double alpha;
        if (fscanf(fp, "%7s %7s %7s %7s %d %d %lf", side, uplo, transa, diag, &m, &n, &alpha) != 7) return 0;
        int dimA = (side[0] == 'L' || side[0] == 'l') ? m : n;
        double *a = xmalloc(sizeof(double) * (size_t)max1(dimA * dimA));
        double *b = xmalloc(sizeof(double) * (size_t)max1(m * n));
        if (!read_f64_row_as_col(fp, dimA, dimA, a) ||
            !read_f64_row_as_col(fp, m, n, b)) {
            free(a); free(b); return 0;
        }
        int lda = max1(dimA), ldb = max1(m);
        dtrsm_(side, uplo, transa, diag, &m, &n, &alpha, a, &lda, b, &ldb, 1, 1, 1, 1);
        printf("OK");
        print_f64_col_as_row(b, m, n);
        printf("\n");
        free(a); free(b);
        return 1;
    }
    if (strcmp(cmd, "dsyrk") == 0) {
        char uplo[8], trans[8];
        int n, k;
        double alpha, beta;
        if (fscanf(fp, "%7s %7s %d %d %lf %lf", uplo, trans, &n, &k, &alpha, &beta) != 6) return 0;
        int ra = (trans[0] == 'N' || trans[0] == 'n') ? n : k;
        int ca = (trans[0] == 'N' || trans[0] == 'n') ? k : n;
        double *a = xmalloc(sizeof(double) * (size_t)max1(ra * ca));
        double *c = xmalloc(sizeof(double) * (size_t)max1(n * n));
        if (!read_f64_row_as_col(fp, ra, ca, a) ||
            !read_f64_row_as_col(fp, n, n, c)) {
            free(a); free(c); return 0;
        }
        int lda = max1(ra), ldc = max1(n);
        dsyrk_(uplo, trans, &n, &k, &alpha, a, &lda, &beta, c, &ldc, 1, 1);
        printf("OK");
        print_f64_col_as_row(c, n, n);
        printf("\n");
        free(a); free(c);
        return 1;
    }
    if (strcmp(cmd, "zherk") == 0) {
        char uplo[8], trans[8];
        int n, k;
        double alpha, beta;
        if (fscanf(fp, "%7s %7s %d %d %lf %lf", uplo, trans, &n, &k, &alpha, &beta) != 6) return 0;
        int ra = (trans[0] == 'N' || trans[0] == 'n') ? n : k;
        int ca = (trans[0] == 'N' || trans[0] == 'n') ? k : n;
        c128_t *a = xmalloc(sizeof(c128_t) * (size_t)max1(ra * ca));
        c128_t *c = xmalloc(sizeof(c128_t) * (size_t)max1(n * n));
        if (!read_c128_row_as_col(fp, ra, ca, a) ||
            !read_c128_row_as_col(fp, n, n, c)) {
            free(a); free(c); return 0;
        }
        int lda = max1(ra), ldc = max1(n);
        zherk_(uplo, trans, &n, &k, &alpha, a, &lda, &beta, c, &ldc, 1, 1);
        printf("OK");
        print_c128_col_as_row(c, n, n);
        printf("\n");
        free(a); free(c);
        return 1;
    }
    if (strcmp(cmd, "dgemv") == 0) {
        char trans[8];
        int m, n;
        double alpha, beta;
        if (fscanf(fp, "%7s %d %d %lf %lf", trans, &m, &n, &alpha, &beta) != 5) return 0;
        int lenX = (trans[0] == 'N' || trans[0] == 'n') ? n : m;
        int lenY = (trans[0] == 'N' || trans[0] == 'n') ? m : n;
        double *a = xmalloc(sizeof(double) * (size_t)max1(m * n));
        double *x = xmalloc(sizeof(double) * (size_t)max1(lenX));
        double *y = xmalloc(sizeof(double) * (size_t)max1(lenY));
        if (!read_f64_row_as_col(fp, m, n, a)) { free(a); free(x); free(y); return 0; }
        for (int i = 0; i < lenX; i++) {
            if (fscanf(fp, "%lf", &x[i]) != 1) { free(a); free(x); free(y); return 0; }
        }
        for (int i = 0; i < lenY; i++) {
            if (fscanf(fp, "%lf", &y[i]) != 1) { free(a); free(x); free(y); return 0; }
        }
        int lda = max1(m), inc = 1;
        dgemv_(trans, &m, &n, &alpha, a, &lda, x, &inc, &beta, y, &inc, 1);
        printf("OK");
        print_f64_vec(y, lenY);
        printf("\n");
        free(a); free(x); free(y);
        return 1;
    }
    if (strcmp(cmd, "dgetrf") == 0) {
        int m, n;
        if (fscanf(fp, "%d %d", &m, &n) != 2) return 0;
        int minmn = m < n ? m : n;
        double *a = xmalloc(sizeof(double) * (size_t)max1(m * n));
        int *ipiv = xmalloc(sizeof(int) * (size_t)max1(minmn));
        if (!read_f64_row_as_col(fp, m, n, a)) { free(a); free(ipiv); return 0; }
        int lda = max1(m), info = 0;
        dgetrf_(&m, &n, a, &lda, ipiv, &info);
        double det = 1.0;
        if (m == n) {
            for (int i = 0; i < n; i++) {
                det *= a[(size_t)i * (size_t)n + (size_t)i];
                if (ipiv[i] != i + 1) det = -det;
            }
        } else {
            det = 0.0;
        }
        printf("OK %d %.17g", info, det);
        for (int i = 0; i < minmn; i++) printf(" %d", ipiv[i] - 1);
        print_f64_col_as_row(a, m, n);
        printf("\n");
        free(a); free(ipiv);
        return 1;
    }
    if (strcmp(cmd, "dpotrf") == 0) {
        char uplo[8];
        int n;
        if (fscanf(fp, "%7s %d", uplo, &n) != 2) return 0;
        double *a = xmalloc(sizeof(double) * (size_t)max1(n * n));
        if (!read_f64_row_as_col(fp, n, n, a)) { free(a); return 0; }
        int lda = max1(n), info = 0;
        dpotrf_(uplo, &n, a, &lda, &info, 1);
        printf("OK %d", info);
        print_f64_col_as_row(a, n, n);
        printf("\n");
        free(a);
        return 1;
    }
    if (strcmp(cmd, "dgesvd") == 0) {
        int m, n;
        if (fscanf(fp, "%d %d", &m, &n) != 2) return 0;
        int minmn = m < n ? m : n;
        double *a = xmalloc(sizeof(double) * (size_t)max1(m * n));
        double *s = xmalloc(sizeof(double) * (size_t)max1(minmn));
        double *u = xmalloc(sizeof(double) * (size_t)max1(m * minmn));
        double *vt = xmalloc(sizeof(double) * (size_t)max1(minmn * n));
        if (!read_f64_row_as_col(fp, m, n, a)) { free(a); free(s); free(u); free(vt); return 0; }
        int lda = max1(m), ldu = max1(m), ldvt = max1(minmn), info = 0, lwork = -1;
        double wkq = 0.0;
        dgesvd_("S", "S", &m, &n, a, &lda, s, u, &ldu, vt, &ldvt, &wkq, &lwork, &info, 1, 1);
        lwork = max1((int)wkq);
        double *work = xmalloc(sizeof(double) * (size_t)lwork);
        dgesvd_("S", "S", &m, &n, a, &lda, s, u, &ldu, vt, &ldvt, work, &lwork, &info, 1, 1);
        printf("OK %d", info);
        print_f64_vec(s, minmn);
        print_f64_col_as_row(u, m, minmn);
        print_f64_col_as_row(vt, minmn, n);
        printf("\n");
        free(work); free(a); free(s); free(u); free(vt);
        return 1;
    }
    if (strcmp(cmd, "dsyevd") == 0) {
        char uplo[8];
        int n;
        if (fscanf(fp, "%7s %d", uplo, &n) != 2) return 0;
        double *a = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *w = xmalloc(sizeof(double) * (size_t)max1(n));
        if (!read_f64_row_as_col(fp, n, n, a)) { free(a); free(w); return 0; }
        int lda = max1(n), info = 0, lwork = -1, liwork = -1;
        double wkq = 0.0;
        int iwkq = 0;
        dsyevd_("V", uplo, &n, a, &lda, w, &wkq, &lwork, &iwkq, &liwork, &info, 1, 1);
        lwork = max1((int)wkq);
        liwork = max1(iwkq);
        double *work = xmalloc(sizeof(double) * (size_t)lwork);
        int *iwork = xmalloc(sizeof(int) * (size_t)liwork);
        dsyevd_("V", uplo, &n, a, &lda, w, work, &lwork, iwork, &liwork, &info, 1, 1);
        printf("OK %d", info);
        print_f64_vec(w, n);
        print_f64_col_as_row(a, n, n);
        printf("\n");
        free(work); free(iwork); free(a); free(w);
        return 1;
    }
    if (strcmp(cmd, "dgeev") == 0) {
        int n;
        if (fscanf(fp, "%d", &n) != 1) return 0;
        double *a = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *wr = xmalloc(sizeof(double) * (size_t)max1(n));
        double *wi = xmalloc(sizeof(double) * (size_t)max1(n));
        double *vl = xmalloc(sizeof(double));
        double *vr = xmalloc(sizeof(double) * (size_t)max1(n * n));
        if (!read_f64_row_as_col(fp, n, n, a)) {
            free(a); free(wr); free(wi); free(vl); free(vr); return 0;
        }
        int lda = max1(n), ldvl = 1, ldvr = max1(n), info = 0, lwork = -1;
        double wkq = 0.0;
        dgeev_("N", "V", &n, a, &lda, wr, wi, vl, &ldvl, vr, &ldvr, &wkq, &lwork, &info, 1, 1);
        lwork = max1((int)wkq);
        double *work = xmalloc(sizeof(double) * (size_t)lwork);
        dgeev_("N", "V", &n, a, &lda, wr, wi, vl, &ldvl, vr, &ldvr, work, &lwork, &info, 1, 1);
        printf("OK %d", info);
        print_f64_vec(wr, n);
        print_f64_vec(wi, n);
        print_f64_col_as_row(vr, n, n);
        printf("\n");
        free(work); free(a); free(wr); free(wi); free(vl); free(vr);
        return 1;
    }
    if (strcmp(cmd, "dgges") == 0) {
        int n;
        if (fscanf(fp, "%d", &n) != 1) return 0;
        double *a = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *b = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *alphar = xmalloc(sizeof(double) * (size_t)max1(n));
        double *alphai = xmalloc(sizeof(double) * (size_t)max1(n));
        double *beta = xmalloc(sizeof(double) * (size_t)max1(n));
        double *q = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *z = xmalloc(sizeof(double) * (size_t)max1(n * n));
        if (!read_f64_row_as_col(fp, n, n, a) ||
            !read_f64_row_as_col(fp, n, n, b)) {
            free(a); free(b); free(alphar); free(alphai); free(beta); free(q); free(z); return 0;
        }
        int lda = max1(n), ldb = max1(n), ldq = max1(n), ldz = max1(n);
        int sdim = 0, info = 0, lwork = -1;
        double wkq = 0.0;
        int *bwork = xmalloc(sizeof(int));
        dgges_("V", "V", "N", dummy_select, &n, a, &lda, b, &ldb, &sdim,
               alphar, alphai, beta, q, &ldq, z, &ldz, &wkq, &lwork, bwork, &info,
               1, 1, 1);
        lwork = max1((int)wkq);
        double *work = xmalloc(sizeof(double) * (size_t)lwork);
        dgges_("V", "V", "N", dummy_select, &n, a, &lda, b, &ldb, &sdim,
               alphar, alphai, beta, q, &ldq, z, &ldz, work, &lwork, bwork, &info,
               1, 1, 1);
        printf("OK %d", info);
        print_f64_vec(alphar, n);
        print_f64_vec(alphai, n);
        print_f64_vec(beta, n);
        print_f64_col_as_row(a, n, n);
        print_f64_col_as_row(b, n, n);
        print_f64_col_as_row(q, n, n);
        print_f64_col_as_row(z, n, n);
        printf("\n");
        free(work); free(bwork); free(a); free(b);
        free(alphar); free(alphai); free(beta); free(q); free(z);
        return 1;
    }
    if (strcmp(cmd, "dggev") == 0) {
        int n;
        if (fscanf(fp, "%d", &n) != 1) return 0;
        double *a = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *b = xmalloc(sizeof(double) * (size_t)max1(n * n));
        double *alphar = xmalloc(sizeof(double) * (size_t)max1(n));
        double *alphai = xmalloc(sizeof(double) * (size_t)max1(n));
        double *beta = xmalloc(sizeof(double) * (size_t)max1(n));
        double *vl = xmalloc(sizeof(double));
        double *vr = xmalloc(sizeof(double) * (size_t)max1(n * n));
        if (!read_f64_row_as_col(fp, n, n, a) ||
            !read_f64_row_as_col(fp, n, n, b)) {
            free(a); free(b); free(alphar); free(alphai); free(beta); free(vl); free(vr); return 0;
        }
        int lda = max1(n), ldb = max1(n), ldvl = 1, ldvr = max1(n), info = 0, lwork = -1;
        double wkq = 0.0;
        dggev_("N", "V", &n, a, &lda, b, &ldb, alphar, alphai, beta,
               vl, &ldvl, vr, &ldvr, &wkq, &lwork, &info, 1, 1);
        lwork = max1((int)wkq);
        double *work = xmalloc(sizeof(double) * (size_t)lwork);
        dggev_("N", "V", &n, a, &lda, b, &ldb, alphar, alphai, beta,
               vl, &ldvl, vr, &ldvr, work, &lwork, &info, 1, 1);
        printf("OK %d", info);
        print_f64_vec(alphar, n);
        print_f64_vec(alphai, n);
        print_f64_vec(beta, n);
        print_f64_col_as_row(vr, n, n);
        printf("\n");
        free(work); free(a); free(b);
        free(alphar); free(alphai); free(beta); free(vl); free(vr);
        return 1;
    }
    return 0;
}

int main(int argc, char **argv) {
    FILE *fp = stdin;
    if (argc >= 2 && strcmp(argv[1], "-") != 0) {
        fp = fopen(argv[1], "r");
        if (!fp) {
            fprintf(stderr, "tensor-blas-oracle: cannot open %s\n", argv[1]);
            return 1;
        }
    }
    char cmd[32];
    while (fscanf(fp, "%31s", cmd) == 1) {
        if (!handle_cmd(fp, cmd)) {
            printf("ERR bad_command_or_args %s\n", cmd);
            if (fp != stdin) fclose(fp);
            return 1;
        }
    }
    if (fp != stdin) fclose(fp);
    return 0;
}
