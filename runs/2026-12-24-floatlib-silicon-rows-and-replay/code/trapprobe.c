/* trapprobe: which si_code does this kernel deliver for a trapped A64 floating-point exception?
   Echo-Merlini, CC0-1.0. For each of the six FPCR trap enables (IOE DZE OFE UFE IXE IDE): enable it,
   read FPCR back (does it stick?), run one instruction that raises that exception, and report either
   "no trap" (with FPSR) or the SIGFPE's si_code. Built and run only on a Deucalion A64FX node. */
#define _GNU_SOURCE
#include <setjmp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static sigjmp_buf env;
static volatile int got_code, got_signo;
static void handler(int sig, siginfo_t *si, void *uc) {
  (void)uc; got_signo = sig; got_code = si->si_code; siglongjmp(env, 1);
}
static uint64_t rd_fpcr(void) { uint64_t v; __asm__ volatile("mrs %0, fpcr" : "=r"(v)); return v; }
static void wr_fpcr(uint64_t v) { __asm__ volatile("msr fpcr, %0" : : "r"(v)); }
static uint64_t rd_fpsr(void) { uint64_t v; __asm__ volatile("mrs %0, fpsr" : "=r"(v)); return v; }
static void wr_fpsr(uint64_t v) { __asm__ volatile("msr fpsr, %0" : : "r"(v)); }

static float op(int k, float a, float b) {
  float r;
  if (k == 0) __asm__ volatile("fdiv %s0, %s1, %s2" : "=w"(r) : "w"(a), "w"(b));
  else if (k == 1) __asm__ volatile("fmul %s0, %s1, %s2" : "=w"(r) : "w"(a), "w"(b));
  else __asm__ volatile("fadd %s0, %s1, %s2" : "=w"(r) : "w"(a), "w"(b));
  return r;
}

int main(void) {
  struct sigaction sa; memset(&sa, 0, sizeof sa);
  sa.sa_sigaction = handler; sa.sa_flags = SA_SIGINFO; sigemptyset(&sa.sa_mask);
  sigaction(SIGFPE, &sa, NULL);
  printf("constants FPE_INTDIV=%d FPE_INTOVF=%d FPE_FLTDIV=%d FPE_FLTOVF=%d FPE_FLTUND=%d FPE_FLTRES=%d FPE_FLTINV=%d FPE_FLTSUB=%d",
         FPE_INTDIV, FPE_INTOVF, FPE_FLTDIV, FPE_FLTOVF, FPE_FLTUND, FPE_FLTRES, FPE_FLTINV, FPE_FLTSUB);
#ifdef FPE_FLTUNK
  printf(" FPE_FLTUNK=%d", FPE_FLTUNK);
#endif
#ifdef SI_KERNEL
  printf(" SI_KERNEL=%d", SI_KERNEL);
#endif
  printf(" SI_USER=%d\n", SI_USER);
  float sub; uint32_t one = 1; memcpy(&sub, &one, 4);
  struct { const char *name; uint64_t bit; int k; float a, b; } c[] = {
    { "IOE 0/0", 1u << 8, 0, 0.0f, 0.0f },
    { "DZE 1/0", 1u << 9, 0, 1.0f, 0.0f },
    { "OFE 3e38*10", 1u << 10, 1, 3e38f, 10.0f },
    { "UFE 1e-30*1e-30", 1u << 11, 1, 1e-30f, 1e-30f },
    { "IXE 1/3", 1u << 12, 0, 1.0f, 3.0f },
    { "IDE sub+1", 1u << 15, 2, 0.0f, 1.0f },
  };
  c[5].a = sub;
  for (unsigned i = 0; i < sizeof c / sizeof c[0]; i++) {
    volatile float a = c[i].a, b = c[i].b;
    got_code = -999; got_signo = 0;
    wr_fpsr(0);
    if (sigsetjmp(env, 1) == 0) {
      wr_fpcr(c[i].bit);
      uint64_t back = rd_fpcr();
      float r = op(c[i].k, a, b);
      uint64_t fpsr = rd_fpsr();
      wr_fpcr(0);
      uint32_t rb; memcpy(&rb, &r, 4);
      printf("%-16s enable 0x%llx readback 0x%llx sticks=%d: no trap, result %08x fpsr 0x%llx\n", c[i].name,
             (unsigned long long)c[i].bit, (unsigned long long)back, (back & c[i].bit) != 0, rb, (unsigned long long)fpsr);
    } else {
      wr_fpcr(0);
      printf("%-16s enable 0x%llx: SIGFPE signo=%d si_code=%d\n", c[i].name, (unsigned long long)c[i].bit,
             got_signo, got_code);
    }
  }
  return 0;
}
