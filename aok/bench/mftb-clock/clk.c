#include <stdio.h>
#include <time.h>
#include <stdint.h>
#include <mach/mach_time.h>
static inline uint64_t cntvct(void){uint64_t v; __asm__ volatile("mrs %0, cntvct_el0":"=r"(v)); return v;}
int main(void){
  const int N=20000000; struct timespec ts; uint64_t s=0,t0,t1;
  #define T(name,expr) t0=clock_gettime_nsec_np(CLOCK_UPTIME_RAW); for(int i=0;i<N;i++){expr;} t1=clock_gettime_nsec_np(CLOCK_UPTIME_RAW); printf("%-28s %.1f ns\n",name,(double)(t1-t0)/N);
  T("clock_gettime MONOTONIC", clock_gettime(CLOCK_MONOTONIC,&ts); s+=ts.tv_nsec)
  T("clock_gettime MONOTONIC_RAW", clock_gettime(CLOCK_MONOTONIC_RAW,&ts); s+=ts.tv_nsec)
  T("nsec_np UPTIME_RAW", s+=clock_gettime_nsec_np(CLOCK_UPTIME_RAW))
  T("mach_absolute_time", s+=mach_absolute_time())
  T("mach_continuous_time", s+=mach_continuous_time())
  T("mrs cntvct_el0", s+=cntvct())
  return (int)(s&1);
}
