// The music's recursive inner loops, which numpy can't vectorise: a state-variable filter with a
// cutoff that moves every sample, plain biquads, feedback delays, and the gain computers for the
// compressor and the limiter. dsp.py compiles this with cc into build/music/ and calls it through
// ctypes. Everything is double precision.
#include <math.h>
#include <stdlib.h>
#include <string.h>

// Topology-preserving state-variable filter (Zavalishin / Simper), cutoff in Hz per sample.
// mode: 0 low-pass, 1 high-pass, 2 band-pass (unity peak), 3 notch. res 0..0.98.
void svf(const double *x, double *y, long n, const double *cutoff, double res, int mode, double sr) {
    double ic1 = 0.0, ic2 = 0.0;
    double k = 2.0 - 2.0 * res;
    double nyq = sr * 0.49;
    for (long i = 0; i < n; i++) {
        double fc = cutoff[i];
        if (fc < 5.0) fc = 5.0;
        if (fc > nyq) fc = nyq;
        double g = tan(M_PI * fc / sr);
        double a1 = 1.0 / (1.0 + g * (g + k));
        double a2 = g * a1;
        double a3 = g * a2;
        double v0 = x[i];
        double v3 = v0 - ic2;
        double v1 = a1 * ic1 + a2 * v3;
        double v2 = ic2 + a2 * ic1 + a3 * v3;
        ic1 = 2.0 * v1 - ic1;
        ic2 = 2.0 * v2 - ic2;
        double out;
        switch (mode) {
            case 0: out = v2; break;
            case 1: out = v0 - k * v1 - v2; break;
            case 2: out = k * v1; break;
            default: out = v0 - k * v1; break;
        }
        y[i] = out;
    }
}

// Direct form I biquad with a0 normalised to 1.
void biquad(const double *x, double *y, long n, double b0, double b1, double b2, double a1, double a2) {
    double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    for (long i = 0; i < n; i++) {
        double v = b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
        x2 = x1; x1 = x[i];
        y2 = y1; y1 = v;
        y[i] = v;
    }
}

static double read_frac(const double *buf, long size, double pos) {
    // pos is a position in a circular buffer; linear interpolation.
    while (pos < 0) pos += size;
    long i0 = (long)pos;
    double f = pos - i0;
    long i1 = i0 + 1;
    i0 %= size; i1 %= size;
    return buf[i0] * (1.0 - f) + buf[i1] * f;
}

// Stereo ping-pong delay. The mono-summed input enters the left line; each line feeds the other,
// so every repeat is one `delay` later than the last and alternates sides. `fb` is the gain per
// repeat. One-pole low-pass and high-pass in the loop (0 turns either off). Output is fully wet.
void pingpong(const double *xl, const double *xr, double *yl, double *yr, long n,
              double delay, double fb, double lp_hz, double hp_hz, double sr) {
    long size = (long)delay + 4;
    double *bl = calloc(size, sizeof(double));
    double *br = calloc(size, sizeof(double));
    double lpa = lp_hz > 0 ? exp(-2.0 * M_PI * lp_hz / sr) : 0.0;
    double hpa = hp_hz > 0 ? exp(-2.0 * M_PI * hp_hz / sr) : 0.0;
    double lpl = 0, lpr = 0, hpl = 0, hpr = 0;
    long w = 0;
    for (long i = 0; i < n; i++) {
        double rpos = (double)w - delay;
        double outl = read_frac(bl, size, rpos);
        double outr = read_frac(br, size, rpos);
        // loop filters on what comes out of each line
        lpl = (1.0 - lpa) * outl + lpa * lpl;
        lpr = (1.0 - lpa) * outr + lpa * lpr;
        double fl = lp_hz > 0 ? lpl : outl;
        double fr = lp_hz > 0 ? lpr : outr;
        hpl = (1.0 - hpa) * fl + hpa * hpl;
        hpr = (1.0 - hpa) * fr + hpa * hpr;
        if (hp_hz > 0) { fl -= hpl; fr -= hpr; }
        yl[i] = fl;
        yr[i] = fr;
        double in = 0.5 * (xl[i] + xr[i]);
        bl[w] = in + fb * fr;     // the left line hears the input and the right line's repeat
        br[w] = fb * fl;          // the right line hears the left line's repeat
        w = (w + 1) % size;
    }
    free(bl); free(br);
}

// Mono feedback delay, fully wet, with a one-pole low-pass in the loop.
void delay_fb(const double *x, double *y, long n, double delay, double fb, double lp_hz, double sr) {
    long size = (long)delay + 4;
    double *b = calloc(size, sizeof(double));
    double lpa = lp_hz > 0 ? exp(-2.0 * M_PI * lp_hz / sr) : 0.0;
    double lp = 0;
    long w = 0;
    for (long i = 0; i < n; i++) {
        double out = read_frac(b, size, (double)w - delay);
        lp = (1.0 - lpa) * out + lpa * lp;
        double f = lp_hz > 0 ? lp : out;
        y[i] = f;
        b[w] = x[i] + fb * f;
        w = (w + 1) % size;
    }
    free(b);
}

// Feed-forward compressor gain from a detector signal (already rectified, e.g. max |L|,|R|).
// RMS-ish smoothing of the detector, soft knee, attack and release in ms. Returns linear gain.
void comp_gain(const double *det, double *gain, long n, double thresh_db, double ratio,
               double knee_db, double attack_ms, double release_ms, double sr) {
    double aa = exp(-1.0 / (attack_ms * 0.001 * sr));
    double ar = exp(-1.0 / (release_ms * 0.001 * sr));
    double ms = 0.0, gr = 0.0;  // gr in dB, positive = reduction
    double rms_a = exp(-1.0 / (0.010 * sr));
    for (long i = 0; i < n; i++) {
        ms = rms_a * ms + (1.0 - rms_a) * det[i] * det[i];
        double lvl = 10.0 * log10(ms + 1e-20);
        double over = lvl - thresh_db;
        double target;
        if (2.0 * over < -knee_db) target = 0.0;
        else if (2.0 * fabs(over) <= knee_db) {
            double t = over + knee_db / 2.0;
            target = (1.0 / ratio - 1.0) * t * t / (2.0 * knee_db);
            target = -target;
        } else target = over * (1.0 - 1.0 / ratio);
        if (target > gr) gr = aa * gr + (1.0 - aa) * target;
        else gr = ar * gr + (1.0 - ar) * target;
        gain[i] = pow(10.0, -gr / 20.0);
    }
}

// Look-ahead brickwall limiter gain. `peak` is the per-sample true-peak estimate (linear).
// Required gain -> forward sliding minimum over `look` samples -> instant attack, exponential
// release -> two moving averages (look/2 each) so the gain is reached smoothly by the time the
// peak arrives and never exceeds what that peak needs. The caller delays nothing: the minimum
// looks ahead, so the gain lines up with the signal as it is.
void limiter_gain(const double *peak, double *gain, long n, double ceiling, long look,
                  double release_ms, double sr) {
    double *req = malloc(n * sizeof(double));
    double *m = malloc(n * sizeof(double));
    for (long i = 0; i < n; i++) {
        double p = peak[i];
        req[i] = p > ceiling ? ceiling / p : 1.0;
    }
    // forward sliding min with a monotonic deque
    long *dq = malloc((n + 1) * sizeof(long));
    long head = 0, tail = 0;
    long j = 0;
    for (long i = 0; i < n; i++) {
        long hi = i + look - 1; if (hi > n - 1) hi = n - 1;
        while (j <= hi) {
            while (tail > head && req[dq[tail - 1]] >= req[j]) tail--;
            dq[tail++] = j; j++;
        }
        while (dq[head] < i) head++;
        m[i] = req[dq[head]];
    }
    free(dq);
    double ar = exp(-1.0 / (release_ms * 0.001 * sr));
    double r = 1.0;
    for (long i = 0; i < n; i++) {
        if (m[i] < r) r = m[i];
        else r = ar * r + (1.0 - ar) * m[i];
        m[i] = r;
    }
    long h = look / 2; if (h < 1) h = 1;
    // two causal moving averages of length h (support 2h-1 < look)
    for (int pass = 0; pass < 2; pass++) {
        double acc = 0.0;
        for (long i = 0; i < n; i++) {
            acc += m[i];
            if (i >= h) acc -= m[i - h];
            long cnt = i + 1 < h ? i + 1 : h;
            req[i] = (acc + (h - cnt) * 1.0) / h;  // treat the time before 0 as gain 1
        }
        memcpy(m, req, n * sizeof(double));
    }
    memcpy(gain, m, n * sizeof(double));
    free(req); free(m);
}
