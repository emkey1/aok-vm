// cli HOST PORT N ROUNDS: N connections at once, each must read a line; counts the outcomes
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <pthread.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <sys/socket.h>
static struct sockaddr_in a;static int ok,closed,reset,tmo,other;static pthread_mutex_t m=PTHREAD_MUTEX_INITIALIZER;
static void*one(void*x){int s=socket(AF_INET,SOCK_STREAM,0),e=0;struct timeval t={4,0};int ct=4;char b[64];ssize_t n=-1;
setsockopt(s,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);
#ifdef TCP_CONNECTIONTIMEOUT
setsockopt(s,IPPROTO_TCP,TCP_CONNECTIONTIMEOUT,&ct,4);
#else
setsockopt(s,IPPROTO_TCP,0x20,&ct,4);
#endif
if(connect(s,(void*)&a,sizeof a))e=errno;else{n=recv(s,b,64,0);if(n<0)e=errno;}
pthread_mutex_lock(&m);if(n>0)ok++;else if(n==0)closed++;else if(e==ECONNRESET||e==ECONNREFUSED)reset++;else if(e==ETIMEDOUT||e==EAGAIN)tmo++;else{other++;fprintf(stderr,"%s\n",strerror(e));}
pthread_mutex_unlock(&m);close(s);return 0;}
int main(int c,char**v){a.sin_family=AF_INET;a.sin_port=htons(atoi(v[2]));inet_pton(AF_INET,v[1],&a.sin_addr);int n=atoi(v[3]);pthread_t t[64];
for(int r=atoi(v[4]);r--;){for(int i=0;i<n;i++)pthread_create(t+i,0,one,0);for(int i=0;i<n;i++)pthread_join(t[i],0);usleep(100000);}
printf("%s:%s ok=%d closed=%d reset=%d timeout=%d other=%d\n",v[1],v[2],ok,closed,reset,tmo,other);}
