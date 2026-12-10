# Local patch: pdfrx_engine 0.4.4

This directory is **pub.dev's `pdfrx_engine` 0.4.4, copied verbatim, with one
bug fixed.** It is wired in through `dependency_overrides` in the app's
`pubspec.yaml`.

## Why this exists

`pdfrx_engine` 0.4.4 does not compile on Dart 3.13 (Flutter 3.47). The failure
is in `lib/src/native/pdf_file_cache.dart`, in `pdfDocumentFromUri`:

```dart
Future<PdfDocument> pdfDocumentFromUri(Uri uri, {..., PdfFileCache? cache, ...}) async {
  ...
  cache ??= await PdfFileCache.fromUri(uri);   // promotes the parameter here...
  return await entryFunctions.openCustom(
    read: (buffer, position, size) async {
      final isAvailable = cache.isCached(blockId);      // ...but not in here
      final readEnd = min(p + size, (blockId + 1) * cache.blockSize);
      await cache.read(buffer, bufferPosition, p, sizeToRead);
    },
    onDispose: () { cache!.close(); },
  );
  } catch (e) {
    await cache.deleteCacheFile();   // nor in a catch block
    cache.close();
  }
```

Dart's flow analysis **cannot promote a nullable parameter inside a closure or
a `catch` block**, so those five dereferences are hard compile errors under
sound null safety:

```
Error: The property 'isCached' can't be unconditionally accessed
       because the receiver can be 'null'.
```

Any AOT/kernel build of the app fails, so this is not a code path that can be
worked around — it blocks every Android and iOS build.

## Why not just upgrade the engine

The engine cannot be upgraded in this project. `excel` (the XLSX codec the
Sheets module uses) requires `archive ^3.6.1`, and:

| pdfrx_engine | needs |
|---|---|
| 0.4.4 (used here) | nothing — no `archive`, no `image` |
| 0.4.5 | `image ^4.8` → `archive ^4.0.7` |
| 0.4.6+ / 0.5 / 0.6 | `archive ^4.0.9` |

`pdfrx` itself therefore also cannot move past the 2.4.x line (pdfrx 2.4.6/2.4.7
require engine ^0.4.5; pdfrx 2.5.0+ requires ^0.5.0; pdfrx 2.6.x requires
^0.6.0). `archive` 3 and `archive` 4 are mutually exclusive.

## The patch

One file changed, `lib/src/native/pdf_file_cache.dart`, in four places, each
tagged with a `LOCAL PATCH` comment:

1. A non-nullable local is captured right after the cache is resolved:
   `final PdfFileCache resolvedCache = cache;`
2. The `read:` closure starts with `final cache = resolvedCache;`
3. The `onDispose:` closure starts with `final cache = resolvedCache;`
4. The `catch` block starts with `final cache = resolvedCache;`

Shadowing keeps every original `cache.` reference unchanged, so the diff is
three added lines and no rewritten logic. Behaviour is identical: `cache` is
guaranteed non-null after the `??=` in all four places, which is exactly the
invariant the original code already assumed.

## Removing this

The patch can go as soon as the app stops depending on `excel`, which frees
`archive ^4` and unblocks `pdfrx 2.6.x`:

1. Replace the XLSX codec in `lib/features/studio/sheets/io/xlsx_codec.dart`
   with one built on `archive ^4` (or drop `excel` entirely).
2. Delete `dependency_overrides` from `pubspec.yaml`.
3. Delete `third_party/`.
4. Bump `pdfrx` to `^2.6.5`.