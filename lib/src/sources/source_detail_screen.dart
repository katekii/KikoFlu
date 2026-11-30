import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../l10n/app_localizations.dart';
import '../models/audio_track.dart';
import '../providers/audio_provider.dart';
import '../providers/audience_provider.dart';
import '../providers/history_provider.dart';
import '../providers/work_detail_display_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../widgets/content_access_gate.dart';
import '../widgets/audience_mode_control.dart';
import '../widgets/global_audio_player_wrapper.dart';
import '../utils/file_icon_utils.dart';
import '../utils/file_tree_utils.dart';
import '../utils/string_utils.dart';
import '../widgets/file_explorer_header.dart';
import '../widgets/file_tree_view.dart';
import '../widgets/metadata_search_chip.dart';
import '../widgets/work_detail/work_cover_frame.dart';
import '../widgets/work_detail/work_detail_responsive_layout.dart';
import '../widgets/title_translation.dart';
import '../widgets/work_detail/work_title_header.dart';
import '../services/audience_policy.dart';
import '../services/log_service.dart';
import '../services/translation_service.dart';
import '../home/home_row.dart';
import '../home/home_rows.dart';
import 'source_models.dart';
import 'source_providers.dart';
import 'source_download.dart';
import 'source_history.dart';
import 'source_library.dart';

class SourceDetailScreen extends ConsumerStatefulWidget {
  const SourceDetailScreen({super.key, required this.work, this.saved});
  final SourceWork work;
  final SourceDetails? saved;
  @override
  ConsumerState<SourceDetailScreen> createState() => _SourceDetailScreenState();
}

class _SourceDetailScreenState extends ConsumerState<SourceDetailScreen>
    with TitleTranslation<SourceDetailScreen> {
  late Future<SourceDetails> _details;
  SourceWork? _resolvedWork;
  bool _busy = false;
  Map<String, String>? _fileTranslations;
  bool _showFileTranslations = false, _translatingFiles = false;

  /// First tap translates every file name; later taps flip back and forth.
  Future<void> _toggleFileTranslations(List<String> titles) async {
    if (_translatingFiles) return;
    if (_fileTranslations != null) {
      setState(() => _showFileTranslations = !_showFileTranslations);
      return;
    }
    setState(() => _translatingFiles = true);
    try {
      final translated = await TranslationService().translateBatch(titles);
      if (!mounted) return;
      setState(() {
        _fileTranslations = {
          for (var i = 0; i < titles.length && i < translated.length; i++)
            titles[i]: translated[i],
        };
        _showFileTranslations = true;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.of(context).translationFailed('$e'))),
        );
      }
    } finally {
      if (mounted) setState(() => _translatingFiles = false);
    }
  }

  void _refresh() => setState(() {
        _details = _load(refresh: true);
      });
  @override
  void initState() {
    super.initState();
    _details = _load();
  }

  Future<SourceDetails> _load({bool refresh = false}) async {
    if (widget.saved != null && !refresh) return widget.saved!;
    final source = ref
        .read(sourceConnectorsProvider)
        .firstWhere((s) => s.id == widget.work.identity.source);
    final details = await source.details(widget.work);
    if (!mounted) return details;
    setState(() => _resolvedWork = details.work);
    final library = await ref.read(sourceLibraryProvider.future);
    if (!mounted) return details;
    await library.remember(details);
    if (mounted) ref.read(sourceLibraryRevisionProvider.notifier).state++;
    return details;
  }

  bool _allowed(String? age) {
    final state = ref.read(audienceProvider);
    return mounted &&
        state.ready &&
        !state.switching &&
        AudiencePolicy.allows(age, state.mode);
  }

  Future<void> _play(SourceTrack track) async {
    if (!_allowed(track.age)) return;
    setState(() => _busy = true);
    try {
      final library = await ref.read(sourceLibraryProvider.future);
      final details = await _details;
      final groups = _groups(details, library);
      final selectedGroup = groups.firstWhere(
        (group) => group.any((entry) => entry.identity == track.identity),
      );
      await library.chooseVariant(selectedGroup, track);
      final queue = <SourceTrack>[
        for (final group in groups)
          identical(group, selectedGroup)
              ? track
              : library.preferredVariant(group),
      ];
      final audioTracks = <AudioTrack>[];
      for (final item in queue) {
        final local = await library.localPath(item);
        final audio = item.toAudioTrack().copyWith(
              workId: syntheticWorkId(details.work.identity.key),
            );
        audioTracks.add(
          local == null
              ? audio
              : audio.copyWith(url: File(local).uri.toString()),
        );
      }
      if (!_allowed(track.age)) return;
      // Written before play so PlaybackHistoryService finds the row for the
      // synthetic workId. Best effort; a failure must not break playback.
      try {
        await ref.read(historyProvider.notifier).addOrUpdate(
              sourceWorkToHistoryWork(details.work),
              sourceWork: details.work,
            );
      } catch (e) {
        LogService.instance
            .warning('Failed to record source history: $e', tag: 'Playback');
      }
      if (!_allowed(track.age)) return;
      await ref
          .read(audioPlayerControllerProvider.notifier)
          .playTracks(audioTracks, startIndex: queue.indexOf(track));
      final player = ref.read(audioPlayerServiceProvider);
      final position = library.positionMs(track.identity.key);
      if (_allowed(track.age) &&
          player.currentTrack?.id == track.identity.key &&
          position > 0 &&
          (player.duration == null ||
              position < player.duration!.inMilliseconds - 3000)) {
        await player.seek(Duration(milliseconds: position));
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<List<SourceTrack>> _groups(
    SourceDetails details,
    SourceLibrary? library,
  ) {
    final tracks = <String, SourceTrack>{};
    for (final track in details.tracks) {
      for (final alternate in library?.verifiedAlternates(track) ?? [track]) {
        if (_allowed(alternate.age)) tracks[alternate.identity.key] = alternate;
      }
    }
    return DuplicateSelector.group(tracks.values.toList());
  }

  void _showError(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _download(SourceTrack track) async {
    try {
      final downloader = await ref.read(sourceDownloaderProvider.future);
      if (!_allowed(track.age)) return;
      await downloader.download(track);
      if (mounted) ref.read(sourceLibraryRevisionProvider.notifier).state++;
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _removeDownload(SourceLibrary library, SourceTrack track) async {
    try {
      await library.removeDownload(track);
      if (mounted) {
        ref.read(sourceLibraryRevisionProvider.notifier).state++;
        setState(() {});
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _openFile(String url) async {
    try {
      if (!await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        throw StateError('This file could not be opened');
      }
    } catch (error) {
      _showError(error);
    }
  }

  // Same header and rows as the Kikoeru file explorer.
  Widget _fileList(
    SourceDetails details,
    List<List<SourceTrack>> groups,
    SourceLibrary? library,
    SourceDownloader? downloader,
  ) {
    final tracks = <String, SourceTrack>{};
    for (final group in groups) {
      final preferred = library?.preferredVariant(group) ??
          DuplicateSelector.preferred(group);
      for (final track in [preferred, ...group.where((t) => t != preferred)]) {
        tracks[track.identity.key] = track;
      }
    }
    final titles = [
      for (final track in tracks.values) track.title,
      for (final file in details.files) file.title,
    ];
    String shown(String title) =>
        _showFileTranslations ? (_fileTranslations?[title] ?? title) : title;
    final items = [
      for (final track in tracks.values)
        {
          'type': 'audio',
          'title': shown(track.title),
          'key': track.identity.key,
        },
      for (final file in details.files)
        {
          'type': FileIconUtils.inferFileType(file.title),
          'title': shown(file.title),
          'url': file.url,
        },
    ];
    SourceTrack? trackOf(FileTreeEntry entry) =>
        tracks[FileTreeUtils.property(entry.item, 'key')];
    final grey = TextStyle(fontSize: 11, color: Colors.grey[600]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FileExplorerHeader(
          title: S.of(context).resourceFiles,
          trailing: titles.isEmpty
              ? null
              : IconButton(
                  tooltip: _showFileTranslations
                      ? S.of(context).showOriginal
                      : S.of(context).translateTitle,
                  onPressed: _translatingFiles
                      ? null
                      : () => _toggleFileTranslations(titles),
                  icon: _translatingFiles
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          Icons.translate,
                          color: _showFileTranslations
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                ),
        ),
        FileTreeView(
          items: items,
          expandedFolders: const {},
          onToggleFolder: (_) {},
          onFileTap: (item, _, __) {
            final track = tracks[FileTreeUtils.property(item, 'key')];
            if (track != null) {
              if (!_busy) _play(track);
            } else {
              _openFile(FileTreeUtils.property(item, 'url') as String);
            }
          },
          metadataBuilder: (context, entry) {
            final track = trackOf(entry);
            if (track == null) return null;
            return Consumer(
              builder: (context, ref, _) {
                final error = ref
                    .watch(sourceDownloadStateProvider(track.identity.key))
                    .value
                    ?.error;
                final info = [
                  if (track.duration != null) formatDuration(track.duration!),
                  if (track.bitrate != null)
                    '${track.codec ?? ''} ${(track.bitrate! / 1000).round()} kb/s'
                        .trim(),
                ].join(' · ');
                if (error != null) {
                  return Text(
                    error,
                    style: grey.copyWith(color: Colors.red.shade400),
                  );
                }
                return info.isEmpty
                    ? const SizedBox.shrink()
                    : Text(info, style: grey);
              },
            );
          },
          trailingBuilder: (context, entry) {
            final track = trackOf(entry);
            if (track == null) {
              return IconButton(
                onPressed: () => _openFile(
                  FileTreeUtils.property(entry.item, 'url') as String,
                ),
                icon: const Icon(Icons.open_in_new),
                color: Colors.blue,
                iconSize: 20,
                tooltip: S.of(context).sourceOpenWebsite,
              );
            }
            return Consumer(
              builder: (context, ref, _) {
                final download = ref
                    .watch(sourceDownloadStateProvider(track.identity.key))
                    .value;
                final active =
                    download?.phase == SourceDownloadPhase.downloading;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (active)
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value:
                              download!.progress > 0 ? download.progress : null,
                        ),
                      ),
                    if (track.downloadable)
                      IconButton(
                        onPressed: active
                            ? () => downloader?.pause(track.identity.key)
                            : () => _download(track),
                        icon: Icon(
                          active ? Icons.pause : Icons.download_outlined,
                        ),
                        iconSize: 20,
                        tooltip: active
                            ? S.of(context).pause
                            : S.of(context).sourceDownload,
                      ),
                    if (library != null)
                      FutureBuilder<String?>(
                        future: library.localPath(track),
                        builder: (context, local) => local.data == null
                            ? const SizedBox.shrink()
                            : IconButton(
                                onPressed: active
                                    ? null
                                    : () => _removeDownload(library, track),
                                icon: const Icon(Icons.delete_outline),
                                color: Colors.red.shade400,
                                iconSize: 20,
                                tooltip: S.of(context).delete,
                              ),
                      ),
                    IconButton(
                      onPressed: _busy ? null : () => _play(track),
                      icon: const Icon(Icons.play_arrow),
                      color: Colors.green,
                      iconSize: 20,
                      tooltip: S.of(context).sourcePlay,
                    ),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final effectiveAge =
        (_resolvedWork ?? widget.saved?.work ?? widget.work).age;
    if (!ContentAccessGate.permits(context, effectiveAge)) {
      return ContentUnavailableScreen(onRetry: _refresh);
    }
    final downloader = ref.watch(sourceDownloaderProvider).value;
    final library = ref.watch(sourceLibraryProvider).value;
    return ContentAccessGate(
      age: effectiveAge,
      builder: (_) => GlobalAudioPlayerWrapper(
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              (_resolvedWork ?? widget.work).catalogCode ?? widget.work.title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
            ),
            backgroundColor: Colors.transparent,
            elevation: 0,
            actions: [
              IconButton(
                tooltip: s.retry,
                icon: const Icon(Icons.refresh),
                onPressed: _refresh,
              ),
              const AudienceModeControl(),
            ],
          ),
          body: FutureBuilder<SourceDetails>(
            future: _details,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${snapshot.error}'),
                        TextButton(
                          onPressed: () => setState(() {
                            _details = _load();
                          }),
                          child: Text(s.retry),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final details = snapshot.data!;
              if (!ContentAccessGate.permits(context, details.work.age)) {
                return Center(child: Text(s.audienceUnavailable));
              }
              final groups = _groups(details, library);
              final work = details.work;
              // onTap overrides the Kikoeru search these chips would otherwise run.
              Widget chip(
                String label,
                MetadataChipTone tone,
                SourceFilterKind kind, {
                String? display,
              }) =>
                  MetadataSearchChip(
                    label: display ?? label,
                    searchKeyword: label,
                    searchTypeLabel: '',
                    searchParams: const {},
                    chipTone: tone,
                    onTap: () => ref
                        .read(searchRequestProvider.notifier)
                        .state = SourceFilter(kind, label),
                    fontSize: 12,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    borderRadius: 6,
                    fontWeight: FontWeight.w500,
                  );
              final colorScheme = Theme.of(context).colorScheme;
              // Same card as WorkDetailScreen's sections.
              Widget section(IconData icon, String title, Widget child) => Card(
                    elevation: 0,
                    color: colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(icon, size: 18, color: colorScheme.primary),
                              const SizedBox(width: 6),
                              Text(
                                title,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.primary,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          child,
                        ],
                      ),
                    ),
                  );
              Widget chips(
                      IconData icon, String title, List<Widget> children) =>
                  children.isEmpty
                      ? const SizedBox.shrink()
                      : section(
                          icon,
                          title,
                          Wrap(spacing: 4, runSpacing: 4, children: children),
                        );
              final tagNames = ref.watch(tagNamesProvider).valueOrNull;
              final locale = Localizations.localeOf(context);
              final related = <SourceFilter>[
                for (final name
                    in (work.credits['voice_actors'] ?? const <String>[])
                        .take(2))
                  SourceFilter(SourceFilterKind.va, name),
                for (final name
                    in (work.credits['circle'] ?? const <String>[]).take(1))
                  SourceFilter(SourceFilterKind.circle, name),
              ];
              return WorkDetailResponsiveLayout(
                onRefresh: () async => _refresh(),
                coverBuilder: (context, isLandscape) => WorkCoverFrame(
                  heroTag: 'source_cover_${work.identity.key}',
                  isLandscape: isLandscape,
                  age: work.age,
                  layers: [
                    if (work.artworkUrl != null)
                      CachedNetworkImage(
                        imageUrl: work.artworkUrl!,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) =>
                            const SizedBox(height: 300),
                      )
                    else
                      const SizedBox(height: 300),
                  ],
                ),
                info: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WorkTitleHeader(
                        title: work.title,
                        translatedTitle: translatedTitle,
                        showTranslation: showTranslation,
                        isTranslating: isTranslating,
                        onTranslate: () => toggleTitleTranslation(work.title),
                        showTranslateButton: ref
                            .watch(workDetailDisplayProvider)
                            .showTranslateButton,
                        showExternalLink: true,
                        onOpenExternalLink: () => launchUrl(
                          Uri.parse(work.pageUrl),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${sourceNames[work.identity.source]}${work.language == null ? '' : ' · ${work.language}'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      chips(Icons.groups, s.circleAndVaSection, [
                        for (final name
                            in work.credits['circle'] ?? const <String>[])
                          chip(
                            name,
                            MetadataChipTone.secondary,
                            SourceFilterKind.circle,
                          ),
                        for (final name
                            in work.credits['voice_actors'] ?? const <String>[])
                          chip(
                            name,
                            MetadataChipTone.tertiary,
                            SourceFilterKind.va,
                          ),
                      ]),
                      chips(Icons.label, s.tagLabel, [
                        for (final tag in work.tags)
                          chip(
                            tag,
                            MetadataChipTone.secondary,
                            SourceFilterKind.tag,
                            display: localizedTagName(tagNames, tag, locale),
                          ),
                      ]),
                      if (work.release?.isNotEmpty == true)
                        section(
                          Icons.calendar_today,
                          s.releaseDate,
                          Text(work.release!.split('T').first),
                        ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _busy || groups.isEmpty
                            ? null
                            : () => _play(
                                  library?.preferredVariant(groups.first) ??
                                      DuplicateSelector.preferred(groups.first),
                                ),
                        icon: const Icon(Icons.play_arrow),
                        label: Text(s.playAll),
                      ),
                      const SizedBox(height: 16),
                      _fileList(details, groups, library, downloader),
                      for (final filter in related)
                        HomeRow(
                          title: s.homeMoreFrom(filter.value),
                          works: ref.watch(homeRowProvider(filter)).whenData(
                                (list) => [
                                  for (final w in list)
                                    if (w.identity != work.identity) w,
                                ],
                              ),
                          seeAll: filter,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
