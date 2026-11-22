#!/usr/bin/env python3
"""Generate checked extension from the 0022 vout and 0021 ES/decoder."""
from difflib import unified_diff
from pathlib import Path
import hashlib,json,sys
repo,pinned=map(Path,sys.argv[1:3]); dest=Path(__file__).resolve().parent
pub=repo/'build/retained-ass-publication'; sel=repo/'build/ass-live-selected-lease'; producer=repo/'build/ass-producer-provenance'
before,after,baseFor={},{},{}
def load(n,base,key):
    before[n]=(base/n).read_text();baseFor[n]=key;return before[n]
def edit(s,a,b):
    assert s.count(a)==1,a
    return s.replace(a,b)
n='src/misc/subpicture.h'
s=load(n,pub,'pub')
s=edit(s,'void orvex_AssLeaseRelease(struct orvex_ass_lease *);','''void orvex_AssLeaseRelease(struct orvex_ass_lease *);
void orvex_AssLeaseRetire(struct orvex_ass_lease *);
struct orvex_ass_lease *orvex_AssLeaseHold(struct orvex_ass_lease *);
struct orvex_ass_owner orvex_AssLeaseCurrent(const struct orvex_ass_lease *);''')
after[n]=s
n='src/misc/subpicture.c'
s=load(n,pub,'pub')
s=edit(s,'    atomic_uint_fast64_t eligible_epoch;', '    atomic_uint_fast64_t eligible_epoch;\n    atomic_bool retired;')
s=edit(s,'    atomic_init(&lease->eligible_epoch, 0);','    atomic_init(&lease->eligible_epoch, 0);\n    atomic_init(&lease->retired, false);')
s=edit(s,'    return lease && owner.decoder == lease->decoder && owner.applied_epoch &&','''    return lease && !atomic_load_explicit(&lease->retired, memory_order_acquire) &&
        owner.decoder == lease->decoder && owner.applied_epoch &&''')
s=edit(s,'void orvex_AssLeaseRelease(struct orvex_ass_lease *lease)','''struct orvex_ass_lease *orvex_AssLeaseHold(struct orvex_ass_lease *lease)
{
    if (lease)
        vlc_atomic_rc_inc(&lease->rc);
    return lease;
}

struct orvex_ass_owner orvex_AssLeaseCurrent(const struct orvex_ass_lease *lease)
{
    if (!lease || atomic_load_explicit(&lease->retired, memory_order_acquire))
        return (struct orvex_ass_owner){0};
    const uint64_t epoch = atomic_load_explicit(&lease->eligible_epoch, memory_order_acquire);
    return epoch ? (struct orvex_ass_owner){lease->decoder, epoch} : (struct orvex_ass_owner){0};
}

void orvex_AssLeaseRetire(struct orvex_ass_lease *lease)
{
    if (lease)
        atomic_store_explicit(&lease->retired, true, memory_order_release);
}

void orvex_AssLeaseRelease(struct orvex_ass_lease *lease)''')
after[n]=s
n='src/video_output/video_output.c'
s=load(n,pinned,'pinned')
s=edit(s,'#include "vout_internal.h"','#include "vout_internal.h"\n#include "../misc/subpicture.h"')
s=edit(s,'void vout_UnregisterSubpictureChannel(','''#if ORVEX_ASS_SPU_PROVENANCE
void vout_AssBindChannel(vout_thread_t *vout, size_t channel, struct orvex_ass_lease *lease)
{
    vout_thread_sys_t *sys = VOUT_THREAD_TO_SYS(vout);
    if (!sys->dummy && sys->spu)
        spu_AssBindChannel(sys->spu, channel, lease);
}
struct orvex_ass_owner vout_AssExpected(vout_thread_t *vout, vout_display_t *display)
{
    vout_thread_sys_t *sys = VOUT_THREAD_TO_SYS(vout);
    /* Renderer is inside this owning vout callback, not a detached module. */
    if (sys->dummy || !sys->spu || sys->display != display)
        return (struct orvex_ass_owner){0};
    return spu_AssExpected(sys->spu);
}
#endif

void vout_UnregisterSubpictureChannel(''')
after[n]=s
n='src/video_output/vout_wrapper.c'
s=load(n,pinned,'pinned')
s=edit(s,'#include "vout_internal.h"','#include "vout_internal.h"\n#include "../misc/subpicture.h"')
s=edit(s,'vout_display_t *vout_OpenWrapper(','''#if ORVEX_ASS_SPU_PROVENANCE
struct orvex_ass_owner orvex_AssExpectedForDisplay(vout_display_t *display)
{
    if (!display || display->owner.viewpoint_moved != VoutViewpointMoved || !display->owner.sys)
        return (struct orvex_ass_owner){0};
    return vout_AssExpected(display->owner.sys, display);
}
#endif

vout_display_t *vout_OpenWrapper(''')
after[n]=s
# Declaration accessible to the module without exposing core owner pointers.
n='src/misc/subpicture.h'
after[n]=edit(after[n],'struct orvex_ass_owner orvex_AssLeaseCurrent(const struct orvex_ass_lease *);','''struct orvex_ass_owner orvex_AssLeaseCurrent(const struct orvex_ass_lease *);
struct orvex_ass_owner orvex_AssExpectedForDisplay(struct vout_display_t *);
void vout_AssBindChannel(vout_thread_t *, size_t, struct orvex_ass_lease *);
void spu_AssBindChannel(spu_t *, size_t, struct orvex_ass_lease *);
struct orvex_ass_owner spu_AssExpected(spu_t *);
struct orvex_ass_owner vout_AssExpected(vout_thread_t *, struct vout_display_t *);''')
s=after[n].replace("vlc_render_subpicture *","struct vlc_render_subpicture *")
after[n]=edit(s,'struct orvex_ass_owner orvex_AssExpectedForDisplay(struct vout_display_t *);','''struct vout_display_t;
struct orvex_ass_owner orvex_AssExpectedForDisplay(struct vout_display_t *);
void vout_AssBindChannel(vout_thread_t *, size_t, struct orvex_ass_lease *);
void spu_AssBindChannel(spu_t *, size_t, struct orvex_ass_lease *);
struct orvex_ass_owner spu_AssExpected(spu_t *);
struct orvex_ass_owner vout_AssExpected(vout_thread_t *, struct vout_display_t *);''')
n='src/video_output/vout_subpictures.c'
s=load(n,producer,'producer')
s=edit(s,'    spu_render_vector entries;\n    size_t id;','''    spu_render_vector entries;
#if ORVEX_ASS_SPU_PROVENANCE
    struct orvex_ass_lease *orvex_lease;
#endif
    size_t id;''')
s=edit(s,'    vlc_vector_init(&channel->entries);','''#if ORVEX_ASS_SPU_PROVENANCE
    channel->orvex_lease = NULL;
#endif
    vlc_vector_init(&channel->entries);''')
s=edit(s,'    for (size_t i = 0; i < sys->channels.size; ++i)\n        spu_channel_Clean(sys, &sys->channels.data[i]);','''    for (size_t i = 0; i < sys->channels.size; ++i)
    {
        spu_channel_Clean(sys, &sys->channels.data[i]);
#if ORVEX_ASS_SPU_PROVENANCE
        orvex_AssLeaseRelease(sys->channels.data[i].orvex_lease);
#endif
    }''')
s=edit(s,'''        if (vlc_vector_push(&sys->channels, channel))
        {
            vlc_mutex_unlock(&sys->lock);''','''        if (vlc_vector_push(&sys->channels, channel))
        {
#if ORVEX_ASS_SPU_PROVENANCE
            /* Another clocked channel supersedes previously queued proof. */
            if (clock)
                for (size_t i = 0; i + 1 < sys->channels.size; ++i)
                    if (sys->channels.data[i].clock)
                        orvex_AssLeaseRetire(sys->channels.data[i].orvex_lease);
#endif
            vlc_mutex_unlock(&sys->lock);''')
s=edit(s,'void spu_UnregisterChannel(spu_t *spu, size_t channel_id)','''#if ORVEX_ASS_SPU_PROVENANCE
void spu_AssBindChannel(spu_t *spu, size_t channel_id, struct orvex_ass_lease *lease)
{
    spu_private_t *sys = container_of(spu, spu_private_t, spu);
    vlc_mutex_lock(&sys->lock);
    struct spu_channel *channel = spu_GetChannel(spu, channel_id, NULL);
    if (channel && channel->clock && channel->order == VLC_VOUT_ORDER_PRIMARY && !channel->orvex_lease)
        channel->orvex_lease = orvex_AssLeaseHold(lease);
    vlc_mutex_unlock(&sys->lock);
}

struct orvex_ass_owner spu_AssExpected(spu_t *spu)
{
    spu_private_t *sys = container_of(spu, spu_private_t, spu);
    struct orvex_ass_owner expected = {0};
    bool has_clocked = false;
    vlc_mutex_lock(&sys->lock);
    for (size_t i = 0; i < sys->channels.size; ++i)
    {
        const struct spu_channel *channel = &sys->channels.data[i];
        if (!channel->clock)
            continue;
        if (has_clocked || channel->order != VLC_VOUT_ORDER_PRIMARY)
        {
            expected = (struct orvex_ass_owner){0};
            break;
        }
        has_clocked = true;
        expected = orvex_AssLeaseCurrent(channel->orvex_lease);
    }
    vlc_mutex_unlock(&sys->lock);
    return expected;
}
#endif

void spu_UnregisterChannel(spu_t *spu, size_t channel_id)''')
s=edit(s,'    vlc_vector_remove(&sys->channels, channel_index);','''#if ORVEX_ASS_SPU_PROVENANCE
    orvex_AssLeaseRelease(channel->orvex_lease);
#endif
    vlc_vector_remove(&sys->channels, channel_index);''')
after[n]=s
n='src/input/decoder.h'
s=load(n,sel,'sel')
s += '''
#if ORVEX_ASS_SPU_PROVENANCE
void orvex_AssPauseDecoderProof(vlc_input_decoder_t *);
#endif
'''
after[n]=s
n='src/input/decoder.c'
s=load(n,sel,'sel')
s=edit(s,'            decoder_Notify(p_owner, on_vout_stopped, p_owner->spu.vout);\n\n            vout_UnregisterSubpictureChannel','''            decoder_Notify(p_owner, on_vout_stopped, p_owner->spu.vout);
#if ORVEX_ASS_SPU_PROVENANCE
            p_owner->orvex_ass_selected = false;
            p_owner->orvex_ass_retired = true;
            orvex_AssLeasePublish(p_owner->orvex_ass_lease, 0);
#endif

            vout_UnregisterSubpictureChannel''')
s=edit(s,'            /* Unregister the SPU channel of the previous vout */','''#if ORVEX_ASS_SPU_PROVENANCE
            /* Do not carry any eligible old sample across renderer replacement. */
            p_owner->orvex_ass_selected = false;
            p_owner->orvex_ass_retired = true;
            orvex_AssLeasePublish(p_owner->orvex_ass_lease, 0);
#endif
            /* Unregister the SPU channel of the previous vout */''')
s=edit(s,'        p_owner->spu.vout = p_vout;\n        Decoder_ReapplyOutState(p_owner);','''        p_owner->spu.vout = p_vout;
#if ORVEX_ASS_SPU_PROVENANCE
        vout_AssBindChannel(p_vout, p_owner->spu.channel, p_owner->orvex_ass_lease);
#endif
        Decoder_ReapplyOutState(p_owner);''')
s=edit(s,'    bool orvex_ass_selected, orvex_ass_retired; /* guarded by decoder FIFO */',
         '    bool orvex_ass_selected, orvex_ass_retired, orvex_ass_preflight_pause; /* decoder FIFO */')
s=edit(s,'    p_owner->orvex_ass_retired = false;', '    p_owner->orvex_ass_retired = false;\n    p_owner->orvex_ass_preflight_pause = false;')
s=s.replace('p_owner->orvex_ass_selected ? OrvexAdvanceAssEpoch(epoch) : 0);',
            '!p_owner->orvex_ass_preflight_pause && p_owner->orvex_ass_selected ? OrvexAdvanceAssEpoch(epoch) : 0);')
s=edit(s,'owner->orvex_ass_selected && !owner->flushing','owner->orvex_ass_selected && !owner->flushing && !owner->orvex_ass_preflight_pause')
s=edit(s,'    /* Stop proof immediately; the module applies this flush asynchronously. */',
    '    p_owner->orvex_ass_preflight_pause = false;\n    /* Stop proof immediately; the module applies this flush asynchronously. */')
s=edit(s,'void vlc_input_decoder_Flush( vlc_input_decoder_t *p_owner )','''#if ORVEX_ASS_SPU_PROVENANCE
void orvex_AssPauseDecoderProof(vlc_input_decoder_t *owner)
{
    if (!owner || !owner->orvex_ass_lease)
        return;
    vlc_fifo_Lock(owner->p_fifo);
    owner->orvex_ass_preflight_pause = true;
    orvex_AssLeasePublish(owner->orvex_ass_lease, 0);
    vlc_fifo_Unlock(owner->p_fifo);
}
#endif

void vlc_input_decoder_Flush( vlc_input_decoder_t *p_owner )''')
after[n]=s
n='src/input/es_out.c'
s=load(n,sel,'sel')
s=edit(s,'#include "decoder.h"','#include "decoder.h"\n#include "../misc/subpicture.h"')
s=edit(s,'    es_out_id_t *p_es;\n\n    input_SendEventCache( p_sys->p_input, 0.0 );','''    es_out_id_t *p_es;
#if ORVEX_ASS_SPU_PROVENANCE
    /* Revoke before the seek events and before flushing other tracks. */
    foreach_es_then_es_slaves(p_es)
        if (p_es != p_next_frame_es && p_es->fmt.i_cat == SPU_ES)
            orvex_AssPauseDecoderProof(p_es->p_dec);
#endif

    input_SendEventCache( p_sys->p_input, 0.0 );''')
after[n]=s
n='modules/video_output/apple/VLCSampleBufferDisplay.m'
s=load(n,pub,'pub')
s=edit(s,'''#if ORVEX_LIVE_ASS_PUBLICATION
    struct orvex_ass_owner _orvexExpectedAss;
#endif''','')
a=s.index('#if ORVEX_LIVE_ASS_PUBLICATION\n            NSNumber *decoder=')
b=s.index('#endif',a)+len('#endif')
s=s[:a]+'''            // App supplies only its immutable session/generation opt-in, never producer numbers.
            _orvexCompositionContext=@{@"session":[context[@"session"] copy],@"generation":@([context[@"generation"] unsignedIntegerValue])};'''+s[b:]
s=edit(s,'BOOL (^liveProof)(void)=OrvexCaptureLiveAssProof(fixtureSpu,sys->_orvexExpectedAss);','''const struct orvex_ass_owner expected=orvex_AssExpectedForDisplay(vd);
                BOOL (^liveProof)(void)=OrvexCaptureLiveAssProof(fixtureSpu,expected);''')
after[n]=s
def sha(s):return hashlib.sha256(s.encode()).hexdigest()
patch=''.join(''.join(unified_diff(before[n].splitlines(True),s.splitlines(True),'a/'+n,'b/'+n,n=0)) for n,s in after.items())
(dest/'0023-direct-vout-ass-supplier.patch').write_text(patch)
(dest/'vout-supplier-manifest.json').write_text(json.dumps(dict(baseFor=baseFor,baseSHA256={n:sha(s) for n,s in before.items()},patchedSHA256={n:sha(s) for n,s in after.items()},patchSHA256=sha(patch)),indent=2)+'\n')
