#ifndef ORVEX_ASS_POOL_PRESSURE_POLICY_H
#define ORVEX_ASS_POOL_PRESSURE_POLICY_H
#import "OrvexASSPoolPressureEvidence.h"
#include <math.h>

typedef struct {
    BOOL active;
    uint32_t episode, episodeSkips, totalSkips, source;
    int64_t newest;
    double since;
} OrvexASSPressure;

// Zero until first episode. State is protected by the owning witness lock.
static inline BOOL OrvexASSPressureExpired(const OrvexASSPressure *p,double now)
{
    return p->active && (!isfinite(now) || now<p->since || now-p->since>=.150);
}

static inline BOOL OrvexASSPressureSkip(OrvexASSPressure *p,int64_t tick,double now,uint32_t source)
{
    if (tick<=0 || !isfinite(now) || !source || OrvexASSPressureExpired(p,now) ||
        (p->active && tick<p->newest)) return NO;
    if (p->active && tick==p->newest) return YES; // Duplicate counts only toward wall guard.
    if (p->totalSkips>=8 || (p->active && p->episodeSkips>=2)) return NO;
    if (!p->active) {
        p->active=YES;p->episode++;p->episodeSkips=0;p->since=now;p->source=source;
    }
    p->episodeSkips++;p->totalSkips++;p->newest=tick;
    return YES;
}

static inline BOOL OrvexASSPressureRecover(OrvexASSPressure *p,int64_t tick,double now,BOOL strictAndAck)
{
    if (!p->active || !strictAndAck || tick<=p->newest || OrvexASSPressureExpired(p,now)) return NO;
    p->active=NO;return YES;
}
#endif
