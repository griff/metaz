#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Tests/build-framework.sh AtomicParsley
xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -framework Foundation -I App/src \
    App/src/MZSubtitleFile.m Tests/SubtitleTests.m -o build/tests/subtitles
xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -framework Foundation -I App/src \
    -framework AVFoundation -Wno-deprecated-declarations App/src/MZSubtitleFile.m Tests/SubtitlePairingTests.m -o build/tests/subtitle-pairing
build/tests/subtitle-pairing
if command -v ffmpeg >/dev/null && command -v ffprobe >/dev/null; then
    work=$(mktemp -d "$PWD/build/tests/media.XXXXXX")
    printf '1\n00:00:00,000 --> 00:00:01,000\nHello\n' > "$work/subtitles.srt"
    ffmpeg -v error -f lavfi -i color=c=black:s=64x64:d=2 -i "$work/subtitles.srt" \
        -map 0:v -map 1:s -c:v libx264 -c:s mov_text -metadata:s:s:0 language=eng \
        -movflags +faststart "$work/source.mp4"
    build/tests/subtitles "$work/source.mp4"
    # Demuxed packet hashes prove media payload and timing are preserved.
    for input in "$work/source.mp4" "$work/source.mp4.forced.mp4"; do
        ffprobe -v error -show_packets -show_data_hash sha256 -of json "$input" > "$input.packets.json"
    done
    cmp "$work/source.mp4.packets.json" "$work/source.mp4.forced.mp4.packets.json"
    echo 'Real MP4 packet hashes and timestamps are unchanged.'
    for layout in front end; do
        movflags=0; if [[ "$layout" == front ]]; then movflags=+faststart; fi
        ffmpeg -v error -f lavfi -i color=c=black:s=64x64:d=2 -i "$work/subtitles.srt" -i "$work/subtitles.srt" -f lavfi -i sine=duration=2 \
            -map 0:v -map 3:a -map 3:a -map 1:s -map 2:s -c:v libx264 -c:a aac -c:s mov_text \
            -metadata:s:a:0 language=eng -metadata:s:a:1 language=fra \
            -metadata:s:s:0 language=eng -metadata:s:s:1 language=eng \
            -movflags "$movflags" "$work/pair-$layout.mp4"
        build/tests/subtitle-pairing "$work/pair-$layout.mp4"
        for input in "$work/pair-$layout.mp4" "$work/pair-$layout.mp4.paired.mp4"; do
            ffprobe -v error -show_packets -show_data_hash sha256 -of json "$input" > "$input.packets.json"
        done
        cmp "$work/pair-$layout.mp4.packets.json" "$work/pair-$layout.mp4.paired.mp4.packets.json"
    done
    echo 'Real MP4 pairing preserves packet hashes and timestamps with moov before/after media.'
else
    build/tests/subtitles
fi

    xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -framework Cocoa -I App/src -F build/Release \
        -framework MetaZKit App/src/MZSubtitleEditor.m Tests/SubtitleEditorTests.m \
        -o build/tests/subtitle-editor
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/subtitle-editor
    if [[ -n "${work:-}" ]]; then
        xcrun clang -fobjc-arc -fobjc-arc-exceptions -fblocks -Wno-deprecated-declarations -framework Cocoa -framework AVFoundation -framework MetaZKit \
            -I App/src -F build/Release App/src/{MZSubtitleEditor,MZWriteQueue,MZWriteQueueStatus,NSUserDefaults+KeyPath}.m \
            Tests/SubtitleQueueTests.m -o build/tests/subtitle-queue
        DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/subtitle-queue "$work/pair-front.mp4" "$work/write-queue"
    fi
