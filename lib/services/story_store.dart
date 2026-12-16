import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Story videos saved to the Journal: each is an entry of its own
/// ([SavedSession.storyId]; its cover is the entry's picture) with its video
/// kept here as documents/stories/<sessionTime>.mp4.
class StoryStore {
  final Future<Directory> Function() _base;
  StoryStore({Future<Directory> Function()? base})
      : _base = base ?? (() async => Directory('${(await getApplicationDocumentsDirectory()).path}/stories'));

  Future<File> fileFor(int sessionTime) async => File('${(await _base()).path}/$sessionTime.mp4');

  /// Keeps the video at [path] for entry [sessionTime].
  Future<File> keep(int sessionTime, String path) async {
    final to = await fileFor(sessionTime);
    await to.parent.create(recursive: true);
    return File(path).copy(to.path);
  }

  /// The entry's video, if it has one.
  Future<File?> videoOf(int sessionTime) async {
    try {
      final f = await fileFor(sessionTime);
      return await f.exists() ? f : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(int sessionTime) async {
    try {
      final f = await fileFor(sessionTime);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
