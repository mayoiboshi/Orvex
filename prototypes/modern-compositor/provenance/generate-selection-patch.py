#!/usr/bin/env python3
"""Generate 0021 atop replayed 0020 plus unchanged pinned ES/decoder header."""
from difflib import unified_diff
import hashlib
import json
from pathlib import Path
import sys

pinned, prior = map(Path, sys.argv[1:3])
dest = Path(__file__).resolve().parent
before, after = {}, {}

def load(name, base):
    before[name] = (base/name).read_text()
    return before[name]

def edit(s, old, new, count=1):
    assert s.count(old)==count, old
    return s.replace(old, new)

name='src/misc/subpicture.h'
s=load(name, prior)
s=edit(s,'void orvex_AssStamp(subpicture_t *, struct orvex_ass_owner);','''struct orvex_ass_lease;
struct orvex_ass_lease *orvex_AssLeaseNew(uint64_t decoder);
void orvex_AssLeasePublish(struct orvex_ass_lease *, uint64_t eligible_epoch);
void orvex_AssLeaseRelease(struct orvex_ass_lease *);
void orvex_AssStamp(subpicture_t *, struct orvex_ass_lease *, uint64_t applied_epoch);''')
after[name]=s

name='src/misc/subpicture.c'
s=load(name, prior)
s=edit(s,'#include <limits.h>','#include <limits.h>\n#include <vlc_atomic.h>')
s=edit(s,'    struct orvex_ass_owner orvex_owner;', '''    struct orvex_ass_owner orvex_owner;
    struct orvex_ass_lease *orvex_lease;''')
s=edit(s,'''void orvex_AssStamp(subpicture_t *spu, struct orvex_ass_owner owner)
{
    if (!owner.decoder || !owner.applied_epoch)
        return;''','''/* Retained by real subtitles/batches; never points back to decoder or input. */
struct orvex_ass_lease {
    vlc_atomic_rc_t rc;
    uint64_t decoder;
    atomic_uint_fast64_t eligible_epoch;
};
struct orvex_ass_lease *orvex_AssLeaseNew(uint64_t decoder)
{
    if (!decoder)
        return NULL;
    struct orvex_ass_lease *lease = malloc(sizeof(*lease));
    if (!lease)
        return NULL;
    vlc_atomic_rc_init(&lease->rc);
    lease->decoder = decoder;
    atomic_init(&lease->eligible_epoch, 0);
    return lease;
}

void orvex_AssLeasePublish(struct orvex_ass_lease *lease, uint64_t eligible_epoch)
{
    if (lease)
        atomic_store_explicit(&lease->eligible_epoch, eligible_epoch, memory_order_release);
}

static bool orvex_AssLeaseMatches(const struct orvex_ass_lease *lease, struct orvex_ass_owner owner)
{
    return lease && owner.decoder == lease->decoder && owner.applied_epoch &&
        owner.applied_epoch == atomic_load_explicit(&lease->eligible_epoch, memory_order_acquire);
}

void orvex_AssLeaseRelease(struct orvex_ass_lease *lease)
{
    if (lease && vlc_atomic_rc_dec(&lease->rc))
        free(lease);
}

void orvex_AssStamp(subpicture_t *spu, struct orvex_ass_lease *lease, uint64_t applied_epoch)
{
    if (!lease)
        return;
    struct orvex_ass_owner owner = {lease->decoder, applied_epoch};
    if (!orvex_AssLeaseMatches(lease, owner))
        return;''')
s=edit(s,'''    if (!spu->p_private->orvex_owner.decoder)
        spu->p_private->orvex_owner = owner;''','''    if (!spu->p_private->orvex_owner.decoder)
    {
        vlc_atomic_rc_inc(&lease->rc);
        spu->p_private->orvex_lease = lease;
        spu->p_private->orvex_owner = owner;
    }''')
s=edit(s,'''    return spu->p_private ? spu->p_private->orvex_owner : (struct orvex_ass_owner){0};''','''    if (spu->p_private && orvex_AssLeaseMatches(spu->p_private->orvex_lease,
                                             spu->p_private->orvex_owner))
        return spu->p_private->orvex_owner;
    return (struct orvex_ass_owner){0};''')
s=edit(s,'        p_private->orvex_owner = (struct orvex_ass_owner){0};','''        p_private->orvex_owner = (struct orvex_ass_owner){0};
        p_private->orvex_lease = NULL;''')
s=edit(s,'        video_format_Clean( &p_subpic->p_private->src );','''#if ORVEX_ASS_SPU_PROVENANCE
        orvex_AssLeaseRelease(p_subpic->p_private->orvex_lease);
#endif
        video_format_Clean( &p_subpic->p_private->src );''')
s=edit(s,'''    struct orvex_ass_owner owner;
    bool rejected;''','''    struct orvex_ass_owner owner;
    struct orvex_ass_lease *lease;
    bool rejected;''')
s=edit(s,'    state->owner = candidate;','''    if (!state->lease)
    {
        state->lease = spu->p_private->orvex_lease;
        vlc_atomic_rc_inc(&state->lease->rc);
    }
    state->owner = candidate;''')
s=edit(s,'    return ((const struct orvex_rendered_spu *)render)->owner;','''    const struct orvex_rendered_spu *state = (const struct orvex_rendered_spu *)render;
    return !state->rejected && orvex_AssLeaseMatches(state->lease, state->owner)
        ? state->owner : (struct orvex_ass_owner){0};''')
s=edit(s,'    vlc_vector_clear( &p_subpic->regions );\n    free( p_subpic );','''    vlc_vector_clear( &p_subpic->regions );
#if ORVEX_ASS_SPU_PROVENANCE
    orvex_AssLeaseRelease(((struct orvex_rendered_spu *)p_subpic)->lease);
#endif
    free( p_subpic );''')
after[name]=s

name='src/input/decoder.h'
s=load(name,pinned)
s += '''
/* Core-private selected-ES binding; is a no-op in ungated builds. */
void orvex_AssSelectDecoder(vlc_input_decoder_t *, bool selected);
'''
after[name]=s

name='src/input/decoder.c'
s=load(name,prior)
s=edit(s,'''    uint64_t orvex_ass_decoder;
    atomic_uint_fast64_t orvex_ass_applied_epoch;''','''    struct orvex_ass_lease *orvex_ass_lease;
    bool orvex_ass_selected, orvex_ass_retired; /* guarded by decoder FIFO */
    atomic_uint_fast64_t orvex_ass_applied_epoch;''')
s=edit(s,'''        orvex_AssStamp(p_subpic, (struct orvex_ass_owner) {
            p_owner->orvex_ass_decoder,
            atomic_load_explicit(&p_owner->orvex_ass_applied_epoch, memory_order_relaxed),
        });''','''        orvex_AssStamp(p_subpic, p_owner->orvex_ass_lease,
            atomic_load_explicit(&p_owner->orvex_ass_applied_epoch, memory_order_relaxed));''')
s=edit(s,'''    p_owner->orvex_ass_decoder = cfg->fmt->i_cat == SPU_ES &&
        cfg->fmt->i_codec == VLC_CODEC_SSA ? OrvexNewAssDecoder() : 0;
    atomic_init(&p_owner->orvex_ass_applied_epoch, p_owner->orvex_ass_decoder ? 1 : 0);''','''    p_owner->orvex_ass_lease = NULL;
    p_owner->orvex_ass_selected = false;
    p_owner->orvex_ass_retired = false;
    atomic_init(&p_owner->orvex_ass_applied_epoch, 0);''')
s=edit(s,'''    assert( p_dec->fmt_in->i_cat != UNKNOWN_ES );

    /* Do not delay sout''','''    assert( p_dec->fmt_in->i_cat != UNKNOWN_ES );
#if ORVEX_ASS_SPU_PROVENANCE
    if (!cfg->sout && cfg->input_type == INPUT_TYPE_PLAYBACK &&
        cfg->fmt->i_cat == SPU_ES && cfg->fmt->i_codec == VLC_CODEC_SSA)
    {
        p_owner->orvex_ass_lease = orvex_AssLeaseNew(OrvexNewAssDecoder());
        atomic_store_explicit(&p_owner->orvex_ass_applied_epoch,
                              p_owner->orvex_ass_lease ? 1 : 0, memory_order_relaxed);
    }
#endif

    /* Do not delay sout''')
s=edit(s,'''OrvexAdvanceAssEpoch(epoch), memory_order_relaxed);''','''OrvexAdvanceAssEpoch(epoch), memory_order_relaxed);
            orvex_AssLeasePublish(p_owner->orvex_ass_lease,
                p_owner->orvex_ass_selected ? OrvexAdvanceAssEpoch(epoch) : 0);''',2)
# keep the synchronous helper formatted correctly
s=edit(s,'''            orvex_AssLeasePublish(p_owner->orvex_ass_lease,
                p_owner->orvex_ass_selected ? OrvexAdvanceAssEpoch(epoch) : 0);
#endif
        p_owner->flushing''','''        orvex_AssLeasePublish(p_owner->orvex_ass_lease,
            p_owner->orvex_ass_selected ? OrvexAdvanceAssEpoch(epoch) : 0);
#endif
        p_owner->flushing''')
s=edit(s,'    block_FifoRelease( p_owner->p_fifo );','''#if ORVEX_ASS_SPU_PROVENANCE
    orvex_AssLeasePublish(p_owner->orvex_ass_lease, 0);
    orvex_AssLeaseRelease(p_owner->orvex_ass_lease);
#endif
    block_FifoRelease( p_owner->p_fifo );''')
s=edit(s,'    p_owner->aborting = true;','''#if ORVEX_ASS_SPU_PROVENANCE
    p_owner->orvex_ass_selected = false;
    orvex_AssLeasePublish(p_owner->orvex_ass_lease, 0);
#endif
    p_owner->aborting = true;''')
s=edit(s,'''void vlc_input_decoder_Flush( vlc_input_decoder_t *p_owner )
{
    vlc_fifo_Lock( p_owner->p_fifo );
    enum es_format_category_e cat = p_owner->cat;''','''void orvex_AssSelectDecoder(vlc_input_decoder_t *owner, bool selected)
{
#if ORVEX_ASS_SPU_PROVENANCE
    if (!owner || !owner->orvex_ass_lease)
        return;
    vlc_fifo_Lock(owner->p_fifo);
    /* A published decoder belongs to one ES. Do not re-arm retired IDs. */
    owner->orvex_ass_retired |= !selected;
    owner->orvex_ass_selected = selected && !owner->aborting && !owner->orvex_ass_retired;
    orvex_AssLeasePublish(owner->orvex_ass_lease,
        owner->orvex_ass_selected && !owner->flushing
            ? atomic_load_explicit(&owner->orvex_ass_applied_epoch, memory_order_relaxed) : 0);
    vlc_fifo_Unlock(owner->p_fifo);
#else
    VLC_UNUSED(owner);
    VLC_UNUSED(selected);
#endif
}

void vlc_input_decoder_Flush( vlc_input_decoder_t *p_owner )
{
    vlc_fifo_Lock( p_owner->p_fifo );
#if ORVEX_ASS_SPU_PROVENANCE
    /* Stop proof immediately; the module applies this flush asynchronously. */
    orvex_AssLeasePublish(p_owner->orvex_ass_lease, 0);
#endif
    enum es_format_category_e cat = p_owner->cat;''')
after[name]=s

name='src/input/es_out.c'
s=load(name,pinned)
s=edit(s,'''    /* Mark it as selected */
    EsOutSendEsEvent(p_sys, es, VLC_INPUT_ES_SELECTED, b_force, vout_order);''','''    /* Mark it as selected. Arm only the live program's primary direct SPU. */
    if (es->fmt.i_cat == SPU_ES && !es->p_master && vout_order == VLC_VOUT_ORDER_PRIMARY)
        orvex_AssSelectDecoder(es->p_dec, true);
    EsOutSendEsEvent(p_sys, es, VLC_INPUT_ES_SELECTED, b_force, vout_order);''')
s=edit(s,'''    assert( p_es->p_pgrm );

    EsOutDeleteSubESes(sys, p_es);''','''    assert( p_es->p_pgrm );

    orvex_AssSelectDecoder(p_es->p_dec, false);
    EsOutDeleteSubESes(sys, p_es);''')
after[name]=s

def sha(s): return hashlib.sha256(s.encode()).hexdigest()
patch=''.join(''.join(unified_diff(before[n].splitlines(True),s.splitlines(True),
                       'a/'+n,'b/'+n,n=0)) for n,s in after.items())
(dest/'0021-live-selected-ass-lease.patch').write_text(patch)
(dest/'selection-manifest.json').write_text(json.dumps(dict(
    baseSHA256={n:sha(s) for n,s in before.items()},
    patchedSHA256={n:sha(s) for n,s in after.items()},patchSHA256=sha(patch)),indent=2)+'\n')
