#include <stdio.h>
#include <stdint.h>
#include <time.h>
#include <unistd.h>
#include <mach/mach_time.h>
static mach_timebase_info_data_t tb;
static int64_t g(void){ uint64_t t=mach_continuous_time(); uint32_t n=tb.numer,d=tb.denom; if(n==d) return t; return (t/d)*n+(t%d)*n/d; }
static int64_t m(void){ struct timespec ts; clock_gettime(CLOCK_MONOTONIC,&ts); return ts.tv_sec*1000000000LL+ts.tv_nsec; }
int main(void){ mach_timebase_info(&tb); printf("timebase %u/%u\n",tb.numer,tb.denom);
 int64_t g0=g(),m0=m(), last=g0, back=0; for(int i=0;i<30000000;i++){ int64_t x=g(); if(x<last) back++; last=x; }
 sleep(3); int64_t g1=g(),m1=m();
 printf("new %lld ns, monotonic %lld ns, diff %lld ns, backwards %lld\n",(long long)(g1-g0),(long long)(m1-m0),(long long)((g1-g0)-(m1-m0)),(long long)back);
 printf("absolute offset new-monotonic %lld ns\n",(long long)(g1-m1)); }
