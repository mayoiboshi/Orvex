#include <stdint.h>
// Scalar state accessed only under the renderer's existing synchronized lock.
// 0 proceeds; 1 drops a bounded pre-bind frame; 2 permanently failed startup.
typedef struct { uint64_t calls; int64_t firstTick; unsigned begun:1,finished:1,aborted:1; } OrvexASSStartupGate;
static inline unsigned OrvexASSStartupObserve(OrvexASSStartupGate *g,int64_t now) {
 if(g->aborted)return 2;
 if(g->finished)return 0;
 if(!g->begun){g->begun=1;g->firstTick=now;}
 if(++g->calls>128 || now<g->firstTick || now-g->firstTick>5000000){g->aborted=1;return 2;}
 return 1;
}
static inline void OrvexASSStartupFinish(OrvexASSStartupGate *g,int bound) {
 g->finished=1;if(!bound)g->aborted=1;
}
