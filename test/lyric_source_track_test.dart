import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kikoeru_flutter/src/models/audio_track.dart';
import 'package:kikoeru_flutter/src/providers/lyric_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('source track never picks a lyric from the Kikoeru file list', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final generatedFor = <String>[];
    container.read(generatedSubtitleLookupProvider.notifier).state =
        (track) async {
      generatedFor.add(track.id);
      return null;
    };
    const track = AudioTrack(
      id: 'src',
      title: 'Rain.mp3',
      url: 'https://example.org/rain.mp3',
      workId: -5,
      sourceKey: 'source:key',
    );
    final kikoeruFiles = [
      {'type': 'audio', 'title': 'Rain.mp3', 'hash': 'a'},
      {'type': 'text', 'title': 'Rain.lrc', 'hash': 'h'},
    ];
    await container
        .read(lyricControllerProvider.notifier)
        .loadLyricForTrack(track, kikoeruFiles);
    // Reaching the generated-subtitle lookup means no server lyric was chosen.
    expect(generatedFor, ['src']);
    expect(container.read(lyricControllerProvider).lyricUrl, isNull);
  });
}
