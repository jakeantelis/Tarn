# Audio sources

Every ambient sound shipped in Tarn must be CC0 or self recorded. The guided meditation voices are the one exception; see below. Record each file here before it is committed.

Files go in `Resources/Sounds/`, named after the soundscape. `Tools/make-loop.sh` cuts each source into a seamless loop: it crossfades the end into the start, sets a steady level and encodes AAC. The original downloads are not kept in the repo.

All files below come from BigSoundBank (https://bigsoundbank.com), released under CC0 (public domain). The license wording was read on each sound's own page on 2026-10-30. Attribution is not required but is appreciated, so credit is given here.

| App file | Source title | Sound no. | Author | License | URL | Loop cut |
|----------|--------------|-----------|--------|---------|-----|----------|
| ocean.m4a | Sea: Waves | s0266 | DenisChardonnet | CC0 | https://bigsoundbank.com/sea-waves-s0266.html | 1s to 56s, 50s loop |
| forest.m4a | Countryside | s0097 | Joseph SARDIN | CC0 | https://bigsoundbank.com/campagne-s0097.html | 6s to 71s, 60s loop |
| birds.m4a | Birds Waking #4 | s1906 | Joseph SARDIN | CC0 | https://bigsoundbank.com/reveil-des-oiseaux-4-s1906.html | 60s to 125s, 60s loop |
| stream.m4a | Forest and Stream #1 | s2713 | Pierre SIBANARCO | CC0 | https://bigsoundbank.com/foret-et-ruisseau-1-s2713.html | 40s to 105s, 60s loop |

No synthesized sounds are shipped. Real CC0 recordings can be added later by dropping a file named after a new soundscape into `Resources/Sounds/`.

## Guided meditation voices
The guided meditation recordings and the spoken breath cues are © 2026 Antelis Labs LLC and may not be reused or redistributed outside Tarn. Everything else in this project is MIT licensed.

Files: `Resources/Voice/meditation-{soft,warm,male}-{5,10,20}.m4a` (nine tracks) and every file in `Resources/Voice/Breath` (the spoken breath cues and intros, in Soft, Warm and Grounded).

The meditation script is our own writing (`Sources/VoiceScript.swift`). The narration recordings, including the spoken breath cues in `Resources/Voice/Breath`, were made for Tarn under a commercial license and are © 2026 Antelis Labs LLC; they may not be reused or redistributed outside Tarn.

## Software
Updates use Sparkle 2.10.1 (https://sparkle-project.org), MIT license. `Tools/fetch-sparkle.sh` downloads the official release at build time and checks its SHA-256. It is not stored in this repository. Its license ships inside the app as `Contents/Resources/Sparkle-LICENSE.txt`.

## Quotes
Quotes shown in the app are from public domain translations. Epictetus (the first Focus line) is shown as widely attributed and is the owner's choice; check the exact wording against a translation (Long, Higginson or Carter) before a public release. The Seneca lines follow Gummere's translation of the Moral Letters (letters 1, 13 and 101).
