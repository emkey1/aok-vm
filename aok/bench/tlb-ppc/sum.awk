function ph(t){ if(t<=21)return "1boot"; if(t>=40&&t<=82)return "2gauge"; if(t>=158&&t<=177)return "3loop"; if(t>=218&&t<=236)return "4copy"; return "5other"}
/ s: / { t=$1+0; p=ph(t); S[p]+=$3+0
 for(i=1;i<=NF;i++){ k=$i; v=$(i+1)+0
  if(k=="lookups")L[p]+=v; if(k=="missed")M[p]+=v; if(k=="victim;"||k=="victim")V[p]+=v
  if(k=="load"||k=="store"||k=="code")F[p]+=v; if(k=="mmio")IO[p]+=v; if(k=="unaligned")U[p]+=v
  if(k=="flushes")FL[p]+=v; if(k=="kept")K[p]+=v; if(k=="lost")LO[p]+=v; if($(i+1)=="ms")MS[p]+=$i } }
END{ for(p in S) printf "%-7s %4.0fs slow/s %8.0f unaligned/s %8.0f mmio/s %7.0f miss/s %7.0f victim %3.0f%% fills/s %6.0f fill %4.1fms/s flush/s %4.0f ctx kept/lost %d/%d\n",p,S[p],L[p]/S[p],U[p]/S[p],IO[p]/S[p],M[p]/S[p],M[p]?100*V[p]/M[p]:0,F[p]/S[p],MS[p]/S[p],FL[p]/S[p],K[p],LO[p] }
