# Introduction [![Build Status](https://github.com/griff/metaz/actions/workflows/build.yml/badge.svg?branch=develop)](https://github.com/griff/metaz/actions/workflows/build.yml)

MetaZ is an mp4 meta-data editor for macOS.  
It started its life when another great meta-data editor MetaX stopped getting
updated, some of the web-services it used changed in ways that broke
functionality and it had some really anoying (to us at least) little missing
things like no proper window resizing. This lead to us starting MetaZ as a
reimplementation of MetaX with a few ideas of our own sprinkled in there.

[issues]: https://github.com/griff/metaz/issues
[flow]: http://scottchacon.com/2011/08/31/github-flow.html

# Bugs / Feature request

For bugs and feature requests you can use our [issue tracker at github][issues]

# Extras

We have created some extra resources and small plugins that were deemed to
small or silly to be included with the main program.

The classic moo from MetaX is finally available via a small MetaZ plugin you
can download from [here](https://github.com/downloads/griff/metaz/Moo.zip).
To install it simply unpack the zip file and drop the unpacked script onto the
MetaZ dock icon.

If you use [Script Debugger](http://www.latenightsw.com/) from Late Night
Software you are in luck because we have created a Script Debugger template
for MetaZ plugins which illustrate the different types of events plugins can
respond to. To get the template [click here](https://github.com/downloads/griff/metaz/MetaZ%20Plugin.sdtemplate.zip)

# Helping out

## Building

To build the project you need to have Xcode and
[Carthage](https://github.com/Carthage/Carthage#quick-start) installed.

Before you can build the project with Xcode you first need to download the
needed submodules:

```
git submodule update --init
```

And then bootstrap the dependencies managed by Carthage:

```
carthage bootstrap
```

After those two steps you should be able to compile the project with Xcode
normally.

## Testing

The tests are in the `Tests` folder and can be written in Objective-C or Swift
with XCTest. Add new files to the `MetaZTests` target. To run the tests, choose
the `MetaZTests` scheme in Xcode and press Command-U, or use:

```
xcodebuild test -scheme MetaZTests -destination platform=macOS
```

They also run on GitHub for every pull request.

## Contribution steps

We follow [GitHub flow][flow], as a workflow. Basically:

- Create a feature branch in your fork
- Make your change with documentation as appropriate
- Please run and test a release build before submitting a pull request!
- Submit a pull request from your branch
- Someone with commit access will review the code and merge it. This applies even if you also have commit access.

## Becoming a committer

Going forward we will follow [rubinius'
lead](http://www.programblings.com/2008/04/15/rubinius-for-the-layman-part-2-how-rubinius-is-friendly/)
and once you have one pull request accepted into MetaZ, we will add you to a
team that has push+pull access. Basically you will get a big green merge
button on other people's pull requests, and you will be able to commit those
pull requests to the griff/metaz master branch.

This _also_ means that you _could_ push your commits directly to
griff/metaz without going through a pull request. We ask that you not do
this, however, so that any code on master has been reviewed. This does not apply
to branches other than master; if there is long-term collaboration happening,
create a feature branch and feel free to push directly to that (but have
commits reviewed before merging that branch into master).

We reserve the right to take away this permission, but in general we trust you
to give it to you.


## Fix forced subtitles


1. Open the **Subtitles** tab.
2. Select one video in MetaZ's file list. Its embedded subtitle tracks load
   automatically, including when you switch between videos. **Use Selected File**
   reloads the selection; **Open File…** still lets you inspect a file directly.
3. Find the subtitle by its **Track Name**, language, and track number. Select its row and choose
   **No forced samples**, **Some samples are forced**, or **All samples are forced**
   below the table. The **Forced** checkbox switches between all and none.
4. Use **Write** to save the selected file, or **Save Copy…** to export a separate file.

For a separate full-subtitle/forced-narrative pair (the Subler workflow):

1. Select the **regular** track, for example **track 5 — English [CC]**.
2. In **Forced companion**, choose **track 4 — English forced narrative**.
3. Click **Configure Pair**. This copies the regular track's language code and
   extended language tag to its companion, marks every companion sample forced,
   clears all-samples-forced on the regular track, puts editable subtitle tracks
   in one nonzero alternate group separate from audio/video, and enables only
   the selected regular subtitle track. Any audio track that already defaults to
   this regular subtitle now points to its forced companion.
4. If an audio track needs an explicit default, open **Audio defaults**, choose
   the audio track, then select the **forced companion**. This is useful when
   the spoken and subtitle language tags differ. Choose **None** to remove an
   existing audio default and let the player select by language.
5. When the status says **Pair valid**, use **Write** or **Save Copy…**.

The selector reads existing `forc` references. Choose **None** to remove a link.
It never guesses a companion from its name or language. **Language** accepts a
three-letter code such as `eng`; **Language tag** accepts an optional extended
tag such as `en-US`; **Group** and **Enabled** expose the track-header settings.
You can edit these manually instead of using **Configure Pair**.

Saving is blocked for self-links, missing or unsupported companions, multiple
references, chains/cycles, mismatched languages/tags, incorrect forced roles,
zero/mismatched subtitle groups, a subtitle group shared with audio/video/chapters,
or a group without exactly one enabled regular track. The status explains what
needs fixing. **Configure Pair** normalizes all editable subtitle groups and
their enabled flags; it does not change other subtitle languages except that of
the chosen companion. Unsupported tracks and unrelated references are preserved.

The editor changes MP4 `tx3g` display flags and pairing metadata without re-encoding or moving media
samples. **Write** and **Write All** include pending subtitle settings along with
the file’s other metadata edits. **Save Copy…** applies only the subtitle
settings to a new file and preserves the original.
Existing destination files cannot be overwritten.
When references or language tags enlarge or shrink the movie metadata, the saved
copy replaces the old movie box with free space and appends the updated movie
box. Sample offsets and media bytes remain intact; the file may grow and its
metadata may move from the beginning to the end. Files ending in an open-ended
media atom larger than 4 GiB require remuxing before metadata growth is possible.

The table lists each embedded subtitle track's format and name (when present in
track-name metadata or the media handler label). Files without a name show
**Unnamed subtitle track**. Names are displayed as supplied by the file; the app
does not infer forced status from a name such as “English (Forced).” The forced
controls read the actual flags and remain accessible at narrow tab widths.
Unsupported formats (including bitmap subtitles, closed captions, WebVTT, and
TTML) remain visible. Selecting an unsupported track shows why its forced
controls are disabled beneath the table.
Only `tx3g` timed text is editable; unsupported tracks are preserved unchanged
when saving a copy. The subtitle table excludes audio, video, and chapter tracks. If no editable
subtitles are present, **Save Copy…** is disabled.

Pending subtitle changes stay with their entry in the file list when you switch
videos or add them to the write queue. For a video opened separately using
**Open File…**, use **Save Copy…** before switching videos. Empty or multiple selections clear the table. Loading failures
appear in the tab instead of leaving the previous video's subtitles visible.

**Some samples are forced** uses individual `frcd` markers already present in
the subtitle samples. **All samples are forced** sets both required display
flags on the track. **No forced samples** clears both flags. All three choices
preserve the sample data. Fragmented
MP4s and movie metadata larger than 64 MiB are rejected explicitly. Player behavior
also depends on language selection and subtitle-track associations.
