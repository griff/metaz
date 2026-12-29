## Provider correctness checks

`Tests/run-tests.sh` builds MetaZKit and runs offline TVDB/TMDB fixtures. They cover TVDB URL-shaped pagination,
reserved query characters, null episode titles, English episode overviews, DVD ordering, metadata mapping,
and supported country-qualified content ratings. Exact/alias show names and a supplied year are ranked ahead of partial matches.
No live provider credentials are required. This change preserves the existing upstream key configuration.
