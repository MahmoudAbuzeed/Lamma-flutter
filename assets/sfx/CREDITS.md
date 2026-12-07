# Sound effects

Every file in this folder is synthesized by `tool/sfx/gen.py` (pure Python, plus ffmpeg to
encode the long cues to AAC): additive mallet, glass and plucked tones built from inharmonic
partials, filtered-noise transients and a short Schroeder reverb, all in E major pentatonic.
The right and wrong answers are the funny ones: a slide whistle, a pop and a ding for right,
a sad trombone (Blossom: a spring and a kazoo) for wrong.
No third-party samples, no attribution needed.

Edit a recipe and re-run the script; the app looks files up by name through `SfxService`, so
keep the names. Short hits are `.wav` (pooled), long cues are `.m4a`. A `*_blossom` file is
the Blossom look's version of the cue with the same name (a music box, higher and softer).
