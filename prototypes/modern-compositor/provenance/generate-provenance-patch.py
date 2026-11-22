#!/usr/bin/env python3
"""Generate explicit producer-side patch against the original pinned VLC sources."""
from difflib import unified_diff
import hashlib
import json
from pathlib import Path
import sys
vlc = Path(sys.argv[1])
dest = Path(__file__).resolve().parent
before = {}

def load(name):
    before[name] = (vlc / name).read_text()
    return before[name]

def replace(text, old, new):
    assert text.count(old) == 1, old
    return text.replace(old, new)

gate = 'ORVEX_ASS_SPU_PROVENANCE'
out = {}
name = 'src/misc/subpicture.h'
out[name] = load(name) + f'''
#ifndef {gate}
#define {gate} 0
#endif
#if {gate}
/* Core-only, numeric identity attached to actual ASS decoder output. */
struct orvex_ass_owner {{
    uint64_t decoder, applied_epoch;
}};
void orvex_AssStamp(subpicture_t *, struct orvex_ass_owner);
struct orvex_ass_owner orvex_AssOwner(const subpicture_t *);
void orvex_AssRecordRendered(vlc_render_subpicture *, const subpicture_t *, bool appended);
struct orvex_ass_owner orvex_AssRenderedOwner(const vlc_render_subpicture *);
#endif
'''

name = 'src/misc/subpicture.c'
s = load(name)
s = replace(s,'    unsigned display_height;\n};','''    unsigned display_height;
#if ORVEX_ASS_SPU_PROVENANCE
    struct orvex_ass_owner orvex_owner;
#endif
};

#if ORVEX_ASS_SPU_PROVENANCE
void orvex_AssStamp(subpicture_t *spu, struct orvex_ass_owner owner)
{
    if (!owner.decoder || !owner.applied_epoch)
        return;
    if (!spu->p_private)
    {
        /* Decoder outputs may have no updater; preserve that contract. */
        subpicture_private_t *priv = calloc(1, sizeof(*priv));
        if (!priv)
            return;
        video_format_Init(&priv->src, 0);
        video_format_Init(&priv->dst, 0);
        spu->p_private = priv;
    }
    if (!spu->p_private->orvex_owner.decoder)
        spu->p_private->orvex_owner = owner;
}

struct orvex_ass_owner orvex_AssOwner(const subpicture_t *spu)
{
    return spu->p_private ? spu->p_private->orvex_owner : (struct orvex_ass_owner){0};
}
#endif''')
s = replace(s, '        p_private->display_height = 0;', '''        p_private->display_height = 0;
#if ORVEX_ASS_SPU_PROVENANCE
        p_private->orvex_owner = (struct orvex_ass_owner){0};
#endif''')
s = replace(s, 'vlc_render_subpicture *vlc_render_subpicture_New( void )', """#if ORVEX_ASS_SPU_PROVENANCE
struct orvex_rendered_spu {
    vlc_render_subpicture base; /* First member, and the only public layout. */
    struct orvex_ass_owner owner;
    bool rejected;
};

void orvex_AssRecordRendered(vlc_render_subpicture *render, const subpicture_t *spu, bool appended)
{
    struct orvex_rendered_spu *state = (struct orvex_rendered_spu *)render;
    if (state->rejected)
        return;
    const struct orvex_ass_owner candidate = orvex_AssOwner(spu);
    if (!appended || !spu->b_subtitle || !candidate.decoder || !candidate.applied_epoch ||
        (state->owner.decoder &&
          (state->owner.decoder != candidate.decoder ||
           state->owner.applied_epoch != candidate.applied_epoch)))
    {
        state->rejected = true;
        state->owner = (struct orvex_ass_owner){0};
        return;
    }
    state->owner = candidate;
}

struct orvex_ass_owner orvex_AssRenderedOwner(const vlc_render_subpicture *render)
{
    if (!render || !render->regions.size)
        return (struct orvex_ass_owner){0};
    return ((const struct orvex_rendered_spu *)render)->owner;
}
#endif

vlc_render_subpicture *vlc_render_subpicture_New( void )""")
s = replace(s, '    vlc_render_subpicture *p_subpic = malloc( sizeof(*p_subpic) );', """#if ORVEX_ASS_SPU_PROVENANCE
    /* Preserve the public view; ownership lives in the actual batch allocation. */
    struct orvex_rendered_spu *state = calloc(1, sizeof(*state));
    vlc_render_subpicture *p_subpic = state ? &state->base : NULL;
#else
    vlc_render_subpicture *p_subpic = malloc( sizeof(*p_subpic) );
#endif""")
out[name] = s

name = 'src/input/decoder.c'
s = load(name)
s = replace(s, '#include "../video_output/vout_internal.h"\n', '''#include "../video_output/vout_internal.h"
#include "../misc/subpicture.h"
#if ORVEX_ASS_SPU_PROVENANCE
/* Zero is permanently disabled rather than wrapping into an old identity. */
static atomic_uint_fast64_t orvex_next_ass_decoder = 1;
static uint64_t OrvexNewAssDecoder(void)
{
    uint_fast64_t next = atomic_load_explicit(&orvex_next_ass_decoder, memory_order_relaxed);
    while (next && !atomic_compare_exchange_weak_explicit(&orvex_next_ass_decoder,
            &next, next == UINT64_MAX ? 0 : next + 1, memory_order_relaxed, memory_order_relaxed))
        ;
    return next;
}
static uint64_t OrvexAdvanceAssEpoch(uint64_t epoch)
{
    return epoch && epoch != UINT64_MAX ? epoch + 1 : 0;
}
#endif
''')
s = replace(s, '    const char *psz_id;\n', '''    const char *psz_id;
#if ORVEX_ASS_SPU_PROVENANCE
    uint64_t orvex_ass_decoder;
    atomic_uint_fast64_t orvex_ass_applied_epoch;
#endif
''')
s = replace(s, '        p_subpic->i_order = p_owner->spu.order++;', '''        p_subpic->i_order = p_owner->spu.order++;
#if ORVEX_ASS_SPU_PROVENANCE
        /* Immutable owning decoder and epoch, not the vout channel/ACK. */
        orvex_AssStamp(p_subpic, (struct orvex_ass_owner) {
            p_owner->orvex_ass_decoder,
            atomic_load_explicit(&p_owner->orvex_ass_applied_epoch, memory_order_relaxed),
        });
#endif''')
s = replace(s, '    p_owner->psz_id = cfg->str_id;', '''    p_owner->psz_id = cfg->str_id;
#if ORVEX_ASS_SPU_PROVENANCE
    p_owner->orvex_ass_decoder = cfg->fmt->i_cat == SPU_ES &&
        cfg->fmt->i_codec == VLC_CODEC_SSA ? OrvexNewAssDecoder() : 0;
    atomic_init(&p_owner->orvex_ass_applied_epoch, p_owner->orvex_ass_decoder ? 1 : 0);
#endif''')
s = replace(s, '            DecoderThread_Flush( p_owner );\n\n            vlc_fifo_Lock( p_owner->p_fifo );', '''            DecoderThread_Flush( p_owner );

            vlc_fifo_Lock( p_owner->p_fifo );
#if ORVEX_ASS_SPU_PROVENANCE
            const uint64_t epoch =
                atomic_load_explicit(&p_owner->orvex_ass_applied_epoch, memory_order_relaxed);
            atomic_store_explicit(&p_owner->orvex_ass_applied_epoch,
                OrvexAdvanceAssEpoch(epoch), memory_order_relaxed);
#endif''')
s = replace(s, '        DecoderThread_Flush(p_owner);\n        vlc_fifo_Lock(p_owner->p_fifo);', """        DecoderThread_Flush(p_owner);
        vlc_fifo_Lock(p_owner->p_fifo);
#if ORVEX_ASS_SPU_PROVENANCE
        const uint64_t epoch =
            atomic_load_explicit(&p_owner->orvex_ass_applied_epoch, memory_order_relaxed);
        atomic_store_explicit(&p_owner->orvex_ass_applied_epoch,
            OrvexAdvanceAssEpoch(epoch), memory_order_relaxed);
#endif""")
out[name] = s

name = 'src/video_output/vout_subpictures.c'
s = load(name)
s = replace(s, '            vlc_vector_push(&output->regions, output_last_ptr);', """#if ORVEX_ASS_SPU_PROVENANCE
            const bool appended = vlc_vector_push(&output->regions, output_last_ptr);
            orvex_AssRecordRendered(output, subpic, appended);
            if (unlikely(!appended))
            {
                picture_Release(output_last_ptr->p_picture);
                free(output_last_ptr);
                continue;
            }
#else
            vlc_vector_push(&output->regions, output_last_ptr);
#endif""")
out[name] = s

def sha(text):
    return hashlib.sha256(text.encode()).hexdigest()
patch = ''.join(''.join(unified_diff(before[n].splitlines(True), s.splitlines(True),
                                     'a/'+n, 'b/'+n, n=0))
                for n, s in out.items())
(dest/'0020-ass-producer-provenance.patch').write_text(patch)
(dest/'manifest.json').write_text(json.dumps(dict(
    sourceSHA256={n:sha(s) for n,s in before.items()},
    patchedSHA256={n:sha(s) for n,s in out.items()},
    patchSHA256=sha(patch), scope='Core-private ASS producer and homogeneous actual region batch only; no live selection binding, admission, export, or packaging'),
    indent=2)+'\n')
