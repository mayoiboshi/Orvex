#import "OrvexASSFixtureTrace.h"
#import <os/lock.h>

// One fixed-test owner per process. Lock scope is bounded scalar updates/copies,
// never ObjC calls, allocations, engine calls, UI, or callbacks. Readiness does
// not consume these diagnostics.
typedef struct {
    uint32_t packet, parsed, allocFail, queue, assEmpty, assNonempty, assImageMax;
    uint32_t prepareNull, prepareEmpty, prepareNonempty;
    int64_t firstPrepareTick, firstAssTick;
} OrvexASSTraceWindow;

typedef struct {
    uint32_t attempt, opened, openFailures;
    OrvexASSTraceWindow a, b;
} OrvexASSTraceCounters;

static os_unfair_lock TraceLock = OS_UNFAIR_LOCK_INIT;
static OrvexASSTraceCounters TraceCounters;
static uint32_t TraceActive, TraceLast;
static void AddBounded(uint32_t *slot, uint32_t add)
{
    const uint32_t remaining = 255 - *slot;
    *slot += add < remaining ? add : remaining;
}

void OrvexASSNoteTrace(uint32_t token, OrvexASSFixtureTraceEvent event, int64_t rawTick, uint32_t value)
{
    if (!token) return;
    // Fixed authored mux-only timeline; compare raw ticks without rewriting them.
    const int64_t aFrom=1021334, aTo=4021334, bFrom=7021334, bTo=11021334;
    const BOOL a=rawTick>=aFrom && rawTick<aTo, b=rawTick>=bFrom && rawTick<bTo;
    if (event>OrvexASSTraceOpenFailure && !a && !b) return;
    os_unfair_lock_lock(&TraceLock);
    if (TraceActive==token) {
        OrvexASSTraceWindow *w=a ? &TraceCounters.a : &TraceCounters.b;
        switch (event) {
        case OrvexASSTraceAttempt: AddBounded(&TraceCounters.attempt,1); break;
        case OrvexASSTraceOpened: AddBounded(&TraceCounters.opened,1); break;
        case OrvexASSTraceOpenFailure: AddBounded(&TraceCounters.openFailures,1); break;
        case OrvexASSTracePacket: AddBounded(&w->packet,1); break;
        case OrvexASSTraceParsed: AddBounded(&w->parsed,value); break;
        case OrvexASSTraceAllocFail: AddBounded(&w->allocFail,1); break;
        case OrvexASSTraceQueue: AddBounded(&w->queue,1); break;
        case OrvexASSTraceASSImages:
            if (value) {
                AddBounded(&w->assNonempty,1);
                if (!w->firstAssTick) w->firstAssTick=rawTick;
                if (value>w->assImageMax) w->assImageMax=value<64 ? value : 64;
            } else AddBounded(&w->assEmpty,1);
            break;
        case OrvexASSTracePrepareNull: AddBounded(&w->prepareNull,1); break;
        case OrvexASSTracePrepareEmpty: AddBounded(&w->prepareEmpty,1); break;
        case OrvexASSTracePrepareNonempty:
            AddBounded(&w->prepareNonempty,1);
            if (!w->firstPrepareTick) w->firstPrepareTick=rawTick;
            break;
        }
    }
    os_unfair_lock_unlock(&TraceLock);
}

static NSDictionary *WindowDictionary(OrvexASSTraceWindow w)
{
    return @{@"packet":@(w.packet),@"parsed":@(w.parsed),@"allocFail":@(w.allocFail),@"queue":@(w.queue),
      @"assEmpty":@(w.assEmpty),@"assNonempty":@(w.assNonempty),@"assImageMax":@(w.assImageMax),
      @"prepareNull":@(w.prepareNull),@"prepareEmpty":@(w.prepareEmpty),@"prepareNonempty":@(w.prepareNonempty),
      @"firstPrepareTick":@(w.firstPrepareTick),@"firstAssTick":@(w.firstAssTick)};
}

static NSDictionary *TraceSnapshot(uint32_t token, BOOL finish)
{
    if (!token) return nil;
    OrvexASSTraceCounters local={0};
    os_unfair_lock_lock(&TraceLock);
    const BOOL matched=TraceActive==token;
    if (matched) {
        local=TraceCounters;
        if (finish) TraceActive=0;
    }
    os_unfair_lock_unlock(&TraceLock);
    if (!matched) return nil;
    return @{@"attempt":@(local.attempt),@"opened":@(local.opened),@"openFailures":@(local.openFailures),
      @"a":WindowDictionary(local.a),@"b":WindowDictionary(local.b)};
}

@interface OrvexASSFixtureTraceRegistry : NSObject<OrvexASSFixtureTraceRegistryAPI> @end
@implementation OrvexASSFixtureTraceRegistry
+ (uint32_t)beginFixedFixtureTrace
{
    os_unfair_lock_lock(&TraceLock);
    uint32_t token=0;
    if (!TraceActive && TraceLast<INT32_MAX) {
        TraceCounters=(OrvexASSTraceCounters){0};
        token=TraceActive=++TraceLast;
    }
    os_unfair_lock_unlock(&TraceLock);
    return token;
}
+ (NSDictionary *)snapshotForToken:(uint32_t)token{return TraceSnapshot(token,NO);}
+ (NSDictionary *)finishForToken:(uint32_t)token{return TraceSnapshot(token,YES);}
@end
