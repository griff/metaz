## Search and metadata workflow checks

Search results prioritize matching show names, explicit season/episode numbers, titles, and years, with stable tie-breaking.
The date is included in TV search terms. File loads present one decision at a time, preserving Apply to all and Cancel for batches.
iTunes TV defaults still fill Artist/Album/Album Artist when Show or Season changes; users can also edit those fields directly.
Write progress parses split/coalesced helper output during menu tracking and reserves completion for final publishing.

Run `Tests/run-tests.sh` for ranking, 16-file batch prompts, cancellation, deferred read completion, and helper progress checks.
When FFmpeg is installed, the progress test also exercises a real helper write while a menu is tracking.
