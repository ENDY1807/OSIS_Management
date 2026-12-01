import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart' show SharePlus, XFile, ShareParams;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:archive/archive.dart';
import '../models/models.dart';
import '../services/data_service.dart';
import '../services/sync_service.dart';
import '../services/baknus_drive_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/localization_service.dart';
import '../services/app_settings_service.dart';
import '../widgets/dynamic_form_field_builder.dart';
import '../app_theme.dart';

const _uuid = Uuid();

enum ClipboardMode { none, copy, cut }

enum ViewMode { grid, list }

enum SortMode { nameAsc, nameDesc, dateNewest, dateOldest }

class ArsipScreen extends StatefulWidget {
  final String username;
  const ArsipScreen({super.key, this.username = ''});

  @override
  State<ArsipScreen> createState() => ArsipScreenState();
}

class ArsipScreenState extends State<ArsipScreen> {
  bool get canGoUp => _currentPath.isNotEmpty;
  void goUp() => _goUp();

  List<Arsip> _allArsip = [];
  List<String> _allFolders = [];
  String _currentPath = ''; // '' represents Root (/)
  String _search = '';
  bool _loading = true;
  ViewMode _viewMode = ViewMode.list;
  SortMode _sortMode = SortMode.dateNewest;
  StreamSubscription<String>? _dataSub;

  // Multi-select state
  bool _isSelectionMode = false;
  final Set<String> _selectedFileIds = {};
  final Set<String> _selectedFolderPaths = {};

  // Clipboard state
  ClipboardMode _clipboardMode = ClipboardMode.none;
  List<Arsip> _clipboardFiles = [];
  List<String> _clipboardFolders = [];

  bool get _canEdit => !AuthService.isReadOnly(widget.username);

  @override
  void initState() {
    super.initState();
    _load();
    _dataSub = DataService.onDataChanged.listen((table) {
      if (table == 'arsip' ||
          table == 'arsip_folder' ||
          table == 'app_settings' ||
          table == 'all') {
        if (mounted) _load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && _allArsip.isEmpty && _allFolders.isEmpty) {
      setState(() => _loading = true);
    }
    try {
      final arsip = await DataService.getArsip();
      final folders = await DataService.getArsipFolders();
      if (!mounted) return;

      // Seed default folders if completely empty
      if (folders.isEmpty && arsip.isEmpty) {
        final defaultFolders = [
          'Surat Masuk',
          'Surat Keluar',
          'Proposal',
          'LPJ',
          'Dokumentasi'
        ];
        for (final f in defaultFolders) {
          await DataService.addArsipFolder(f);
        }
        final reloadedFolders = await DataService.getArsipFolders();
        if (!mounted) return;
        setState(() {
          _allArsip = arsip;
          _allFolders = reloadedFolders;
          _loading = false;
        });
        return;
      }

      setState(() {
        _allArsip = arsip;
        _allFolders = folders;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Gagal memuat arsip: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  // ── Path & Navigation Helpers ──────────────────────────────────────────────
  List<String> get _pathSegments {
    if (_currentPath.isEmpty) return [];
    return _currentPath.split('/');
  }

  void _navigateToPath(String path) {
    setState(() {
      _currentPath = path;
      _search = '';
      _clearSelection();
    });
  }

  void _goUp() {
    if (_currentPath.isEmpty) return;
    final segs = _pathSegments;
    if (segs.length <= 1) {
      _navigateToPath('');
    } else {
      _navigateToPath(segs.sublist(0, segs.length - 1).join('/'));
    }
  }

  // ── Known Folders & Hierarchy Helper ───────────────────────────────────────
  Set<String> _getAllKnownFolders() {
    final Set<String> all = {};
    for (final f in _allFolders) {
      final clean = f.trim();
      if (clean.isEmpty || clean.toLowerCase() == 'root') continue;
      final parts = clean.split('/');
      String current = '';
      for (final p in parts) {
        final segment = p.trim();
        if (segment.isEmpty || segment.toLowerCase() == 'root') continue;
        current = current.isEmpty ? segment : '$current/$segment';
        all.add(current);
      }
    }
    for (final a in _allArsip) {
      final clean = a.kategori.trim();
      if (clean.isEmpty || clean.toLowerCase() == 'root') continue;
      final parts = clean.split('/');
      String current = '';
      for (final p in parts) {
        final segment = p.trim();
        if (segment.isEmpty || segment.toLowerCase() == 'root') continue;
        current = current.isEmpty ? segment : '$current/$segment';
        all.add(current);
      }
    }
    return all;
  }

  // Subfolders inside current path
  List<String> get _currentSubfolders {
    final allKnown = _getAllKnownFolders();
    final Set<String> result = {};
    if (_currentPath.isEmpty) {
      for (final f in allKnown) {
        final top = f.split('/').first;
        result.add(top);
      }
    } else {
      final prefix = '$_currentPath/';
      for (final f in allKnown) {
        if (f.startsWith(prefix) && f != _currentPath) {
          final rest = f.substring(prefix.length);
          final directChild = rest.split('/').first;
          result.add('$_currentPath/$directChild');
        }
      }
    }
    var list = result.toList();
    if (_search.isNotEmpty) {
      list = list
          .where((p) =>
              p.split('/').last.toLowerCase().contains(_search.toLowerCase()))
          .toList();
    }
    list.sort((a, b) => a
        .split('/')
        .last
        .toLowerCase()
        .compareTo(b.split('/').last.toLowerCase()));
    return list;
  }

  // Files inside current path
  List<Arsip> get _currentFiles {
    var files = _allArsip.where((a) {
      if (a.keterangan == '__folder__' || a.nomorSurat == '__dir__') {
        return false;
      }
      if (_currentPath.isEmpty) {
        return a.kategori.isEmpty || a.kategori == 'Root';
      }
      return a.kategori == _currentPath;
    }).toList();

    if (_search.isNotEmpty) {
      files = files
          .where((a) =>
              a.judul.toLowerCase().contains(_search.toLowerCase()) ||
              a.nomorSurat.toLowerCase().contains(_search.toLowerCase()) ||
              a.deskripsi.toLowerCase().contains(_search.toLowerCase()))
          .toList();
    }

    switch (_sortMode) {
      case SortMode.nameAsc:
        files.sort(
            (a, b) => a.judul.toLowerCase().compareTo(b.judul.toLowerCase()));
        break;
      case SortMode.nameDesc:
        files.sort(
            (a, b) => b.judul.toLowerCase().compareTo(a.judul.toLowerCase()));
        break;
      case SortMode.dateNewest:
        files.sort((a, b) => b.tanggal.compareTo(a.tanggal));
        break;
      case SortMode.dateOldest:
        files.sort((a, b) => a.tanggal.compareTo(b.tanggal));
        break;
    }
    return files;
  }

  // ── Multi-select operations ────────────────────────────────────────────────
  void _toggleFileSelection(String id) {
    setState(() {
      if (_selectedFileIds.contains(id)) {
        _selectedFileIds.remove(id);
      } else {
        _selectedFileIds.add(id);
      }
      _isSelectionMode =
          _selectedFileIds.isNotEmpty || _selectedFolderPaths.isNotEmpty;
    });
  }

  void _toggleFolderSelection(String path) {
    setState(() {
      if (_selectedFolderPaths.contains(path)) {
        _selectedFolderPaths.remove(path);
      } else {
        _selectedFolderPaths.add(path);
      }
      _isSelectionMode =
          _selectedFileIds.isNotEmpty || _selectedFolderPaths.isNotEmpty;
    });
  }

  void _selectAll() {
    setState(() {
      _selectedFileIds.addAll(_currentFiles.map((f) => f.id));
      _selectedFolderPaths.addAll(_currentSubfolders);
      _isSelectionMode = true;
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedFileIds.clear();
      _selectedFolderPaths.clear();
      _isSelectionMode = false;
    });
  }

  int get _selectedCount =>
      _selectedFileIds.length + _selectedFolderPaths.length;

  // ── Clipboard (Copy / Cut / Paste) ─────────────────────────────────────────
  void _copySelected() {
    final files =
        _allArsip.where((a) => _selectedFileIds.contains(a.id)).toList();
    final folders = _selectedFolderPaths.toList();
    setState(() {
      _clipboardFiles = files;
      _clipboardFolders = folders;
      _clipboardMode = ClipboardMode.copy;
      _clearSelection();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.content_copy_rounded,
                color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
                child: Text(
                    '${files.length + folders.length} item disalin. Buka folder tujuan lalu tekan Tempel.')),
          ],
        ),
        backgroundColor: kPrimaryDark,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _cutSelected() {
    final files =
        _allArsip.where((a) => _selectedFileIds.contains(a.id)).toList();
    final folders = _selectedFolderPaths.toList();
    setState(() {
      _clipboardFiles = files;
      _clipboardFolders = folders;
      _clipboardMode = ClipboardMode.cut;
      _clearSelection();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.content_cut_rounded,
                color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
                child: Text(
                    '${files.length + folders.length} item dipotong (Move). Buka folder tujuan lalu tekan Tempel.')),
          ],
        ),
        backgroundColor: Colors.orange.shade800,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _pasteClipboard() async {
    if (_clipboardMode == ClipboardMode.none) return;
    setState(() => _loading = true);
    try {
      if (_clipboardMode == ClipboardMode.cut) {
        final ids = _clipboardFiles.map((f) => f.id).toList();
        await DataService.moveArsipToFolder(ids, _currentPath);

        for (final oldPath in _clipboardFolders) {
          final folderName = oldPath.split('/').last;
          final newPath =
              _currentPath.isEmpty ? folderName : '$_currentPath/$folderName';
          if (oldPath != newPath) {
            await DataService.renameArsipFolder(oldPath, newPath);
          }
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(Icons.check_circle_outline,
                      color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text('Berhasil memindahkan item'),
                ],
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else if (_clipboardMode == ClipboardMode.copy) {
        await DataService.copyArsipToFolder(_clipboardFiles, _currentPath);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(Icons.check_circle_outline,
                      color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text('Berhasil menyalin file'),
                ],
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
      _clipboardFiles.clear();
      _clipboardFolders.clear();
      _clipboardMode = ClipboardMode.none;
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Gagal menempelkan: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _cancelClipboard() {
    setState(() {
      _clipboardMode = ClipboardMode.none;
      _clipboardFiles.clear();
      _clipboardFolders.clear();
    });
  }

  // ── Move to specific folder dialog (Bertahap / Hierarchical) ──────────────
  void _showMoveDialog(List<Arsip> filesToMove,
      {List<String> foldersToMove = const []}) {
    if (filesToMove.isEmpty && foldersToMove.isEmpty) return;

    // Start at Root
    String targetPath = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setM) {
            final allKnown = _getAllKnownFolders();

            // Subfolders inside current targetPath in dialog
            final Set<String> directSubfolders = {};
            if (targetPath.isEmpty) {
              for (final f in allKnown) {
                final top = f.split('/').first;
                directSubfolders.add(top);
              }
            } else {
              final prefix = '$targetPath/';
              for (final f in allKnown) {
                if (f.startsWith(prefix) && f != targetPath) {
                  final rest = f.substring(prefix.length);
                  final directChild = rest.split('/').first;
                  directSubfolders.add('$targetPath/$directChild');
                }
              }
            }

            // Exclude moving a folder into itself or its children
            final validSubfolders = directSubfolders.where((sub) {
              for (final fm in foldersToMove) {
                if (sub == fm || sub.startsWith('$fm/')) return false;
              }
              return true;
            }).toList();
            validSubfolders.sort((a, b) => a
                .split('/')
                .last
                .toLowerCase()
                .compareTo(b.split('/').last.toLowerCase()));

            final totalItems = filesToMove.length + foldersToMove.length;
            final pathSegments =
                targetPath.isEmpty ? <String>[] : targetPath.split('/');

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.75,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Handle
                  Center(
                      child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                              color: kPrimary,
                              borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(height: 16),

                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: kAccent.withAlpha(25),
                            borderRadius: BorderRadius.circular(10)),
                        child: const Icon(Icons.drive_file_move_rounded,
                            color: kAccent, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Pindahkan $totalItems Item',
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: kTextDark)),
                            Text(
                              targetPath.isEmpty
                                  ? 'Lokasi saat ini: Root (/)'
                                  : 'Lokasi: $targetPath',
                              style: const TextStyle(
                                  fontSize: 11, color: kTextMid),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      // Quick create subfolder button
                      IconButton(
                        icon: const Icon(Icons.create_new_folder_outlined,
                            color: kAccent),
                        tooltip: 'Buat Folder di Sini',
                        onPressed: () {
                          final fNameC = TextEditingController();
                          showDialog(
                            context: ctx,
                            builder: (dCtx) => AlertDialog(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16)),
                              title: const Text('Folder Baru',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold)),
                              content: TextField(
                                controller: fNameC,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  labelText: 'Nama Folder',
                                  hintText: 'Masukkan nama folder baru',
                                ),
                              ),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(dCtx),
                                    child: const Text('Batal')),
                                ElevatedButton(
                                  onPressed: () async {
                                    final name = fNameC.text.trim();
                                    if (name.isEmpty) return;
                                    final newFullPath = targetPath.isEmpty
                                        ? name
                                        : '$targetPath/$name';
                                    await DataService.addArsipFolder(
                                        newFullPath);
                                    if (!_allFolders.contains(newFullPath)) {
                                      _allFolders.add(newFullPath);
                                    }
                                    if (dCtx.mounted) Navigator.pop(dCtx);
                                    setM(() {});
                                  },
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: kAccent),
                                  child: const Text('Buat'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Breadcrumb Navigation in Dialog
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: kBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          InkWell(
                            onTap: () => setM(() => targetPath = ''),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                              child: Row(
                                children: [
                                  Icon(Icons.home_rounded,
                                      size: 16,
                                      color: targetPath.isEmpty
                                          ? kAccent
                                          : kTextMid),
                                  const SizedBox(width: 4),
                                  Text('Root',
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: targetPath.isEmpty
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: targetPath.isEmpty
                                              ? kAccent
                                              : kTextDark)),
                                ],
                              ),
                            ),
                          ),
                          for (int i = 0; i < pathSegments.length; i++) ...[
                            const Icon(Icons.chevron_right_rounded,
                                size: 16, color: kTextLight),
                            InkWell(
                              onTap: () {
                                final newTarget =
                                    pathSegments.sublist(0, i + 1).join('/');
                                setM(() => targetPath = newTarget);
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 4),
                                child: Text(
                                  pathSegments[i],
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: i == pathSegments.length - 1
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: i == pathSegments.length - 1
                                        ? kAccent
                                        : kTextDark,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Back to parent directory button
                  if (targetPath.isNotEmpty)
                    InkWell(
                      onTap: () {
                        if (pathSegments.length <= 1) {
                          setM(() => targetPath = '');
                        } else {
                          setM(() => targetPath = pathSegments
                              .sublist(0, pathSegments.length - 1)
                              .join('/'));
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.arrow_upward_rounded,
                                size: 18, color: kAccent),
                            SizedBox(width: 10),
                            Text('..',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: kTextDark)),
                          ],
                        ),
                      ),
                    ),

                  // Subfolders List (Hierarchical / Bertahap)
                  Expanded(
                    child: validSubfolders.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.folder_open_rounded,
                                    size: 44, color: Colors.grey.shade300),
                                const SizedBox(height: 8),
                                const Text(
                                  'Tidak ada subfolder di dalam folder ini',
                                  style:
                                      TextStyle(fontSize: 13, color: kTextMid),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Tekan "Pindahkan ke Sini" untuk memindahkan ke "${targetPath.isEmpty ? "Root" : targetPath.split("/").last}"',
                                  style: const TextStyle(
                                      fontSize: 11, color: kTextLight),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: validSubfolders.length,
                            separatorBuilder: (context, index) =>
                                const Divider(height: 1),
                            itemBuilder: (ctx, idx) {
                              final subPath = validSubfolders[idx];
                              final subName = subPath.split('/').last;
                              final subCount = _allArsip
                                  .where((a) =>
                                      (a.kategori == subPath ||
                                          a.kategori.startsWith('$subPath/')) &&
                                      a.keterangan != '__folder__' &&
                                      a.nomorSurat != '__dir__')
                                  .length;
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                leading: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                      color: kAccent.withAlpha(20),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: const Icon(Icons.folder_rounded,
                                      color: kAccent, size: 20),
                                ),
                                title: Text(subName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: kTextDark)),
                                subtitle: Text(
                                    '$subCount item • Ketuk untuk masuk',
                                    style: const TextStyle(
                                        fontSize: 11, color: kTextLight)),
                                trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    color: kTextMid,
                                    size: 20),
                                onTap: () {
                                  // Navigate inside this folder (bertahap)
                                  setM(() => targetPath = subPath);
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),

                  // Bottom Action Button: Pindahkan ke Sini
                  ElevatedButton.icon(
                    icon: const Icon(Icons.drive_file_move_rounded, size: 18),
                    label: Text(
                      'Pindahkan ke ${targetPath.isEmpty ? "Root (/)" : targetPath.split("/").last}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      setState(() => _loading = true);
                      try {
                        // Move files
                        if (filesToMove.isNotEmpty) {
                          final ids = filesToMove.map((f) => f.id).toList();
                          await DataService.moveArsipToFolder(ids, targetPath);
                        }

                        // Move folders
                        for (final oldPath in foldersToMove) {
                          final folderName = oldPath.split('/').last;
                          final newPath = targetPath.isEmpty
                              ? folderName
                              : '$targetPath/$folderName';
                          if (oldPath != newPath) {
                            await DataService.renameArsipFolder(
                                oldPath, newPath);
                          }
                        }

                        final targetLabel =
                            targetPath.isEmpty ? 'Root (/)' : targetPath;
                        final totalItems =
                            filesToMove.length + foldersToMove.length;
                        await NotificationService.notifyUpdate(
                          title: 'File / Folder Dipindahkan',
                          message:
                              '$totalItems item dipindahkan ke folder $targetLabel oleh ${widget.username}',
                          category: 'arsip',
                          actor: widget.username,
                        );

                        _clearSelection();
                        await _load();

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(Icons.check_circle_outline,
                                      color: Colors.white, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '$totalItems item berhasil dipindahkan ke ${targetPath.isEmpty ? "Root (/)" : targetPath}',
                                    ),
                                  ),
                                ],
                              ),
                              backgroundColor: Colors.green,
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('Gagal memindahkan: $e'),
                                backgroundColor: Colors.red),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _loading = false);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── Compress & Archive to ZIP (Simpan Langsung ke Perangkat) ──────────────
  List<Arsip> _resolveAllFilesFromSelection({
    List<String>? folderPaths,
    List<String>? fileIds,
  }) {
    final Set<String> targetIds = Set<String>.from(fileIds ?? []);
    final folders = folderPaths ?? [];

    for (final folder in folders) {
      final clean = folder.trim();
      final folderFiles = _allArsip.where((a) {
        if (a.keterangan == '__folder__' || a.nomorSurat == '__dir__') return false;
        return a.kategori == clean || a.kategori.startsWith('$clean/');
      });
      for (final f in folderFiles) {
        targetIds.add(f.id);
      }
    }

    return _allArsip.where((a) => targetIds.contains(a.id)).toList();
  }

  Future<void> _archiveSelectedToZip() async {
    await _exportZipArchive(
      zipTitle: 'Pilihan_Arsip_OSIS',
    );
  }

  void _promptExportZipOptions() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentFolderFiles = _currentFiles;
    final allFiles = _allArsip
        .where((a) => a.nomorSurat != '__dir__' && a.keterangan != '__folder__')
        .toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131A26) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: isDark
              ? const Border(top: BorderSide(color: Color(0xFF263348)))
              : null,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF263348) : kPrimary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withAlpha(isDark ? 40 : 25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.archive_rounded,
                      color: Colors.amber, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Download / Arsip ke ZIP',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : kTextDark,
                        ),
                      ),
                      Text(
                        'Berkas akan dikonversi menjadi .zip dan langsung disimpan ke perangkat Anda.',
                        style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white70 : kTextMid),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_currentPath.isNotEmpty) ...[
              ElevatedButton.icon(
                icon: const Icon(Icons.folder_zip_rounded, size: 18),
                label: Text(
                    'Download Folder Ini ($_currentPath) • ${currentFolderFiles.length} File'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _exportZipArchive(
                    customFolders: [_currentPath],
                    zipTitle: 'Folder_${_currentPath.replaceAll('/', '_')}',
                  );
                },
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              icon: const Icon(Icons.all_inbox_rounded, size: 18),
              label: Text(
                  'Download Seluruh Arsip OSIS • ${allFiles.length} File'),
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? Colors.white : kTextDark,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _exportZipArchive(
                  customFiles: allFiles,
                  zipTitle: 'Semua_Arsip_OSIS',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportZipArchive({
    List<Arsip>? customFiles,
    List<String>? customFolders,
    String? zipTitle,
  }) async {
    List<Arsip> targetFiles = [];
    if (customFiles != null && customFiles.isNotEmpty) {
      targetFiles = customFiles
          .where((a) =>
              a.nomorSurat != '__dir__' && a.keterangan != '__folder__')
          .toList();
    } else if (customFolders != null && customFolders.isNotEmpty) {
      targetFiles =
          _resolveAllFilesFromSelection(folderPaths: customFolders);
    } else if (_isSelectionMode && _selectedCount > 0) {
      targetFiles = _resolveAllFilesFromSelection(
        folderPaths: _selectedFolderPaths.toList(),
        fileIds: _selectedFileIds.toList(),
      );
    } else {
      targetFiles = _currentFiles;
    }

    if (targetFiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Tidak ada file arsip yang dapat dikonversi ke ZIP'),
            backgroundColor: Colors.orange),
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    int progressCount = 0;
    final totalCount = targetFiles.length;
    StateSetter? dialogSetState;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (d) => StatefulBuilder(
        builder: (dCtx, setD) {
          dialogSetState = setD;
          return Dialog(
            backgroundColor: isDark ? const Color(0xFF131A26) : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: kAccent),
                  const SizedBox(height: 16),
                  Text(
                    'Mengunduh & Mengompres Berkas ($progressCount/$totalCount)...',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDark ? Colors.white : kTextDark,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'File ZIP akan langsung disimpan ke perangkat Anda',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : kTextMid),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    try {
      final archive = Archive();

      for (final a in targetFiles) {
        Uint8List? fileBytes;
        String fileName = a.judul.trim();

        if (a.fileUrl.isNotEmpty) {
          try {
            final res = await http
                .get(Uri.parse(a.fileUrl))
                .timeout(const Duration(seconds: 15));
            if (res.statusCode == 200) {
              fileBytes = res.bodyBytes;
              final uri = Uri.parse(a.fileUrl);
              final seg = uri.pathSegments.lastOrNull ?? '';
              if (seg.contains('.')) {
                final ext = seg.split('.').last;
                if (!fileName.toLowerCase().endsWith('.$ext'.toLowerCase())) {
                  fileName = '$fileName.$ext';
                }
              }
            }
          } catch (_) {}
        }

        if (fileBytes == null) {
          final content =
              'Judul: ${a.judul}\nFolder: ${a.kategori}\nTanggal: ${DateFormat('dd MMMM yyyy', 'id').format(a.tanggal)}\nDiupload Oleh: ${a.pembuatId}\nKeterangan: ${a.keterangan}\nURL Unduhan: ${a.fileUrl}';
          fileBytes = Uint8List.fromList(content.codeUnits);
          if (!fileName.toLowerCase().endsWith('.txt')) {
            fileName = '$fileName.txt';
          }
        }

        // Jalur di dalam ZIP (misal: "Surat Masuk/surat.pdf")
        String inZipPath = fileName;
        if (a.kategori.isNotEmpty && a.kategori != 'Root') {
          inZipPath = '${a.kategori}/$fileName';
        }

        archive.addFile(ArchiveFile(inZipPath, fileBytes.length, fileBytes));
        progressCount++;
        dialogSetState?.call(() {});
      }

      final zipEncoder = ZipEncoder();
      final zipBytes = zipEncoder.encode(archive);

      if (mounted && Navigator.canPop(context)) {
        Navigator.pop(context); // Tutup dialog progress
      }

      if (zipBytes == null) {
        throw Exception('Gagal mengompresi data arsip');
      }

      final dateStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final defaultZipName = '${zipTitle ?? "Arsip_OSIS"}_$dateStr.zip';

      File? targetSavedFile;

      // 1. Simpan ke Desktop jika tersedia FilePicker.saveFile
      if (!kIsWeb &&
          (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        try {
          final chosenPath = await FilePicker.saveFile(
            dialogTitle: 'Pilih Lokasi Penyimpanan File ZIP',
            fileName: defaultZipName,
            type: FileType.custom,
            allowedExtensions: ['zip'],
            bytes: Uint8List.fromList(zipBytes),
          );
          if (chosenPath != null && chosenPath.isNotEmpty) {
            final saveFile = File(
                chosenPath.endsWith('.zip') ? chosenPath : '$chosenPath.zip');
            if (!await saveFile.exists() || await saveFile.length() == 0) {
              await saveFile.writeAsBytes(zipBytes);
            }
            targetSavedFile = saveFile;
          }
        } catch (_) {}
      }

      // 2. Jika Mobile atau user batalkan FilePicker pada desktop, simpan ke direktori unduhan lokal
      if (targetSavedFile == null) {
        Directory? baseDir;
        try {
          baseDir = await getDownloadsDirectory();
        } catch (_) {}
        baseDir ??= await getApplicationDocumentsDirectory();
        final localFile = File('${baseDir.path}/$defaultZipName');
        await localFile.writeAsBytes(zipBytes);
        targetSavedFile = localFile;
      }

      _clearSelection();

      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131A26) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: isDark
                ? const Border(top: BorderSide(color: Color(0xFF263348)))
                : null,
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF263348) : kPrimary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.withAlpha(isDark ? 40 : 25),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.check_circle_rounded,
                        color: Colors.green, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'File ZIP Berhasil Disimpan ke Perangkat!',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : kTextDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${targetSavedFile?.path.split(Platform.pathSeparator).last} (${(zipBytes.length / (1024 * 1024) > 1 ? "${(zipBytes.length / (1024 * 1024)).toStringAsFixed(2)} MB" : "${(zipBytes.length / 1024).toStringAsFixed(1)} KB")})',
                          style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white70 : kTextMid),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Tersimpan di: ${targetSavedFile?.path}',
                          style: TextStyle(
                              fontSize: 10,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : Colors.grey.shade600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Buka / Ekstrak File ZIP',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (targetSavedFile != null) {
                    await OpenFilex.open(targetSavedFile.path);
                  }
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('Bagikan File ZIP (Share)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? Colors.white : kTextDark,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (targetSavedFile != null) {
                    await SharePlus.instance.share(ShareParams(
                      files: [
                        XFile(targetSavedFile.path, mimeType: 'application/zip')
                      ],
                      text:
                          'Arsip OSIS: ${targetSavedFile.path.split(Platform.pathSeparator).last}',
                    ));
                  }
                },
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        if (Navigator.canPop(context)) Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Gagal membuat ZIP: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  // ── Delete batch ───────────────────────────────────────────────────────────
  Future<void> _deleteSelected() async {
    final count = _selectedCount;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(LocalizationService.tr('arsip_delete_confirm')),
        content: Text(LocalizationService.currentLocale.value.languageCode ==
                'en'
            ? 'Are you sure you want to permanently delete $count selected item(s)?'
            : 'Yakin ingin menghapus $count item yang dipilih secara permanen?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(LocalizationService.tr('btn_cancel'))),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: Text(LocalizationService.tr('btn_delete')),
            onPressed: () => Navigator.pop(d, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          ),
        ],
      ),
    );
    if (ok != true) {
      _clearSelection();
      return;
    }

    setState(() => _loading = true);
    final countFiles = _selectedFileIds.length;
    final countFolders = _selectedFolderPaths.length;
    for (final id in _selectedFileIds) {
      await DataService.deleteArsip(id);
    }
    for (final path in _selectedFolderPaths) {
      await DataService.deleteArsipFolder(path);
    }
    final locLabel = _currentPath.isEmpty ? 'Root (/)' : _currentPath;
    await NotificationService.notifyUpdate(
      title: 'Item Arsip Dihapus',
      message:
          '$countFiles file dan $countFolders folder di $locLabel telah dihapus oleh ${widget.username}',
      category: 'arsip',
      actor: widget.username,
    );
    _clearSelection();
    await _load();
  }

  // ── Create New Folder Modal ────────────────────────────────────────────────
  void _showCreateFolderDialog() {
    final namaC = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131A26) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: isDark
              ? const Border(
                  top: BorderSide(color: Color(0xFF263348), width: 1))
              : null,
        ),
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
                child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF263348) : kPrimary,
                        borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text(LocalizationService.tr('arsip_folder_add'),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : kTextDark)),
            const SizedBox(height: 4),
            Text(
                _currentPath.isEmpty
                    ? 'Folder akan dibuat di Root (/)'
                    : 'Folder dibuat di: $_currentPath',
                style: TextStyle(
                    fontSize: 12,
                    color: isDark ? const Color(0xFF94A3B8) : kTextMid)),
            const SizedBox(height: 16),
            TextField(
              controller: namaC,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                labelText: LocalizationService.tr('arsip_folder_name'),
                labelStyle:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                prefixIcon: const Icon(Icons.create_new_folder_outlined,
                    color: kAccent),
                hintText: 'Masukkan nama folder baru',
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.create_new_folder_rounded, size: 18),
              label: Text(LocalizationService.tr('btn_create_folder'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              onPressed: () async {
                final folderName = namaC.text.trim();
                if (folderName.isEmpty) return;
                final fullPath = _currentPath.isEmpty
                    ? folderName
                    : '$_currentPath/$folderName';

                if (_allFolders.contains(fullPath)) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                        content: Text('Folder dengan nama ini sudah ada'),
                        backgroundColor: Colors.orange),
                  );
                  return;
                }

                await DataService.addArsipFolder(fullPath);
                final locLabel =
                    _currentPath.isEmpty ? 'Root (/)' : _currentPath;
                await NotificationService.notifyUpdate(
                  title: 'Folder Baru Dibuat',
                  message:
                      'Folder "$folderName" dibuat di lokasi $locLabel oleh ${widget.username}',
                  category: 'arsip',
                  actor: widget.username,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Rename Folder Modal ────────────────────────────────────────────────────
  void _showRenameFolderDialog(String oldPath) {
    final oldName = oldPath.split('/').last;
    final nameC = TextEditingController(text: oldName);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131A26) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: isDark
              ? const Border(
                  top: BorderSide(color: Color(0xFF263348), width: 1))
              : null,
        ),
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
                child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF263348) : kPrimary,
                        borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text(LocalizationService.tr('btn_rename'),
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : kTextDark)),
            const SizedBox(height: 16),
            TextField(
              controller: nameC,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                labelText: LocalizationService.tr('arsip_folder_name'),
                labelStyle:
                    TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                prefixIcon: const Icon(Icons.edit_outlined, color: kAccent),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(LocalizationService.tr('btn_save_changes'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              onPressed: () async {
                final newName = nameC.text.trim();
                if (newName.isEmpty || newName == oldName) {
                  Navigator.pop(ctx);
                  return;
                }
                final segs = oldPath.split('/');
                segs[segs.length - 1] = newName;
                final newPath = segs.join('/');

                await DataService.renameArsipFolder(oldPath, newPath);
                await NotificationService.notifyUpdate(
                  title: 'Folder Diubah Nama',
                  message:
                      'Folder "$oldName" diubah menjadi "$newName" oleh ${widget.username}',
                  category: 'arsip',
                  actor: widget.username,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _load();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Upload / Add File Modal ────────────────────────────────────────────────
  void _showFileForm({Arsip? existing}) async {
    final configuredFields = List<AppCustomInputField>.from(
      AppSettingsService.customFieldsNotifier.value['arsip'] ?? [],
    );

    final Map<String, TextEditingController> controllers = {};
    final Map<String, dynamic> dynamicValues = {};

    String fileUrl = existing?.fileUrl ?? '';
    String? pickedFileName;
    Uint8List? pickedFileBytes;
    bool uploading = false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sekbid = await AuthService.getUserName() ?? '';

    for (final field in configuredFields) {
      if (field.id == 'ars_nama') {
        controllers[field.id] =
            TextEditingController(text: existing?.judul ?? '');
        dynamicValues[field.id] = existing?.judul ?? '';
      } else if (field.id == 'ars_folder') {
        final options = field.options.isNotEmpty
            ? field.options
            : [
                'Surat Masuk',
                'Surat Keluar',
                'Proposal Kegiatan',
                'LPJ Kegiatan',
                'Dokumentasi',
                'SK & Sertifikat'
              ];
        dynamicValues[field.id] =
            _currentPath.isNotEmpty ? _currentPath : options.first;
      } else if (field.id == 'ars_file') {
        dynamicValues[field.id] = fileUrl;
      } else if (field.id == 'ars_ket') {
        controllers[field.id] =
            TextEditingController(text: existing?.keterangan ?? '');
        dynamicValues[field.id] = existing?.keterangan ?? '';
      } else {
        if (field.type == InputFieldType.date) {
          dynamicValues[field.id] = existing?.tanggal ?? DateTime.now();
        } else if (field.type == InputFieldType.dropdown &&
            field.options.isNotEmpty) {
          dynamicValues[field.id] = field.options.first;
        } else {
          controllers[field.id] = TextEditingController(text: '');
          dynamicValues[field.id] = '';
        }
      }
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131A26) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: isDark
                ? const Border(
                    top: BorderSide(color: Color(0xFF263348), width: 1))
                : null,
          ),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                    child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF263348) : kPrimary,
                            borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 16),
                Text(
                    existing == null
                        ? LocalizationService.tr('arsip_file_add')
                        : LocalizationService.tr('arsip_file_edit'),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : kTextDark)),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.folder_rounded, size: 16, color: kAccent),
                  const SizedBox(width: 6),
                  Text(
                      _currentPath.isEmpty
                          ? 'Lokasi: Root (/)'
                          : 'Lokasi: $_currentPath',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? const Color(0xFF94A3B8) : kTextMid)),
                ]),
                const SizedBox(height: 16),

                // Render semua kolom berdasarkan configuredFields dari Admin Settings
                ...configuredFields.map((field) {
                  if (field.id == 'ars_file') {
                    final maxMb = AppSettingsService.arsipMaxMbNotifier.value;
                    final allowedExts =
                        AppSettingsService.arsipAllowedExtsNotifier.value;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () async {
                          final result = await FilePicker.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: allowedExts.isNotEmpty
                                ? allowedExts
                                : [
                                    'pdf',
                                    'doc',
                                    'docx',
                                    'xls',
                                    'xlsx',
                                    'ppt',
                                    'pptx',
                                    'jpg',
                                    'jpeg',
                                    'png',
                                    'zip',
                                    'txt'
                                  ],
                          );
                          if (result == null) return;
                          final f = result.files.first;
                          final fBytes = await f.readAsBytes();

                          if (fBytes.lengthInBytes > maxMb * 1024 * 1024) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                                content: Text(
                                    'Ukuran file (${(fBytes.lengthInBytes / (1024 * 1024)).toStringAsFixed(1)} MB) melebihi batas maksimal $maxMb MB'),
                                backgroundColor: Colors.red,
                                duration: const Duration(seconds: 4),
                              ));
                            }
                            return;
                          }
                          setModal(() {
                            pickedFileName = f.name;
                            pickedFileBytes = fBytes;
                            dynamicValues[field.id] = f.name;
                            if (controllers['ars_nama'] != null &&
                                controllers['ars_nama']!.text.trim().isEmpty) {
                              controllers['ars_nama']!.text =
                                  f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
                              dynamicValues['ars_nama'] =
                                  controllers['ars_nama']!.text;
                            }
                          });
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText:
                                '${field.label}${field.isRequired ? ' *' : ''} (Maks ${AppSettingsService.arsipMaxMbNotifier.value} MB)',
                            labelStyle: TextStyle(
                                color:
                                    isDark ? Colors.white70 : Colors.black54),
                            prefixIcon: const Icon(Icons.upload_file_outlined,
                                color: kAccent),
                            suffixIcon: pickedFileName != null
                                ? IconButton(
                                    icon: Icon(Icons.close,
                                        size: 18,
                                        color: isDark
                                            ? Colors.white70
                                            : kTextLight),
                                    onPressed: () => setModal(() {
                                      pickedFileName = null;
                                      pickedFileBytes = null;
                                      dynamicValues[field.id] = '';
                                    }),
                                  )
                                : null,
                          ),
                          child: Text(
                            pickedFileName ??
                                (fileUrl.isNotEmpty
                                    ? '(File tersimpan di cloud)'
                                    : (field.placeholder.isNotEmpty
                                        ? field.placeholder
                                        : LocalizationService.tr(
                                            'btn_choose_file'))),
                            style: TextStyle(
                              fontSize: 13,
                              color: pickedFileName != null
                                  ? (isDark ? Colors.white : kTextDark)
                                  : (isDark
                                      ? const Color(0xFF94A3B8)
                                      : kTextLight),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    );
                  }

                  return DynamicFormFieldBuilder.buildField(
                    context: context,
                    field: field,
                    isDark: isDark,
                    controllers: controllers,
                    dynamicValues: dynamicValues,
                    setModalState: setModal,
                  );
                }),

                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: uploading
                      ? null
                      : () async {
                          final judul = controllers['ars_nama']?.text.trim() ??
                              dynamicValues['ars_nama']?.toString().trim() ??
                              (existing != null ? existing.judul : '');

                          if (judul.isEmpty &&
                              configuredFields.any(
                                  (f) => f.id == 'ars_nama' && f.isRequired)) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content: Text('Nama file tidak boleh kosong'),
                                  backgroundColor: Colors.orange),
                            );
                            return;
                          }

                          final keterangan =
                              controllers['ars_ket']?.text.trim() ??
                                  dynamicValues['ars_ket']?.toString().trim() ??
                                  (existing?.keterangan ?? '');
                          final folder =
                              dynamicValues['ars_folder']?.toString() ??
                                  _currentPath;
                          final targetPath =
                              folder.isNotEmpty ? folder : _currentPath;

                          DateTime finalTanggal = existing?.tanggal ?? DateTime.now();
                          if (dynamicValues['ars_tgl'] is DateTime) {
                            finalTanggal = dynamicValues['ars_tgl'] as DateTime;
                          } else if (dynamicValues['ars_tgl'] != null && dynamicValues['ars_tgl'].toString().isNotEmpty) {
                            finalTanggal = DateTime.tryParse(dynamicValues['ars_tgl'].toString()) ?? finalTanggal;
                          }

                          String uploader = existing?.pembuatId ?? '';
                          if (uploader.isEmpty) {
                            uploader = widget.username.isNotEmpty ? widget.username : sekbid;
                          }
                          if (uploader.isEmpty) {
                            uploader = await AuthService.getUserName() ?? 'ADMIN';
                          }

                          setModal(() => uploading = true);
                          try {
                            if (pickedFileBytes != null &&
                                pickedFileName != null) {
                              fileUrl = await DataService.uploadArsipFile(
                                  pickedFileBytes!, pickedFileName!,
                                  folderPath: targetPath);
                            }
                            String finalJudul = judul.isNotEmpty
                                ? judul
                                : (pickedFileName ?? 'Berkas Arsip');
                            if (pickedFileName != null &&
                                pickedFileName!.contains('.')) {
                              final ext =
                                  '.${pickedFileName!.split('.').last}';
                              if (!finalJudul
                                  .toLowerCase()
                                  .endsWith(ext.toLowerCase())) {
                                finalJudul = '$finalJudul$ext';
                              }
                            }
                            final a = Arsip(
                              id: existing?.id ?? _uuid.v4(),
                              judul: finalJudul,
                              kategori: targetPath,
                              deskripsi: existing?.deskripsi ?? '',
                              nomorSurat: existing?.nomorSurat ?? '',
                              tanggal: finalTanggal,
                              pembuatId: uploader,
                              fileUrl: fileUrl,
                              keterangan: keterangan,
                            );
                            if (existing == null) {
                              await DataService.addArsip(a);
                              final folderName =
                                  targetPath.isEmpty ? 'Root (/)' : targetPath;
                              await NotificationService.notifyUpdate(
                                title: 'File Arsip Ditambahkan',
                                message:
                                    'File "${a.judul}" ditambahkan di folder $folderName oleh ${widget.username}',
                                category: 'arsip',
                                actor: widget.username,
                              );
                            } else {
                              await DataService.updateArsip(a);
                              final folderName =
                                  targetPath.isEmpty ? 'Root (/)' : targetPath;
                              await NotificationService.notifyUpdate(
                                title: 'File Arsip Diperbarui',
                                message:
                                    'File "${a.judul}" di folder $folderName diperbarui oleh ${widget.username}',
                                category: 'arsip',
                                actor: widget.username,
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _load();
                          } catch (e) {
                            setModal(() => uploading = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                    content: Text('Gagal menyimpan: $e'),
                                    backgroundColor: Colors.red),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 2,
                  ),
                  child: uploading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(LocalizationService.tr('btn_save'),
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── File Detail & Action Modal ─────────────────────────────────────────────
  void _showFileDetail(Arsip a) {
    bool loading = false;
    bool downloading = false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF131A26) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: isDark
                ? const Border(
                    top: BorderSide(color: Color(0xFF263348), width: 1))
                : null,
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                  child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF263348) : kPrimary,
                          borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Row(children: [
                _fileFormatBadge(a.fileUrl, a.judul),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(a.judul,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : kTextDark)),
                      Text(
                          'Lokasi: ${a.kategori.isEmpty ? "Root (/)" : a.kategori}',
                          style: TextStyle(
                              fontSize: 11,
                              color:
                                  isDark ? const Color(0xFF94A3B8) : kTextMid)),
                    ])),
              ]),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _detailRow('Tanggal',
                  DateFormat('dd MMMM yyyy', 'id').format(a.tanggal)),
              if (a.nomorSurat.isNotEmpty)
                _detailRow('Nomor Dokumen', a.nomorSurat),
              _detailRow('Diupload Oleh',
                  a.pembuatId.isNotEmpty ? AuthService.getDisplayName(a.pembuatId) : 'Sistem / Pengguna'),
              if (a.deskripsi.isNotEmpty) _detailRow('Deskripsi', a.deskripsi),
              _detailRow('Keterangan',
                  a.keterangan.isNotEmpty ? a.keterangan : '-'),
              const SizedBox(height: 20),

              // Open file button
              if (a.fileUrl.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.visibility_rounded, size: 18),
                    label: Text(loading ? 'Membuka File...' : 'Buka File'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: (loading || downloading)
                        ? null
                        : () async {
                            setModal(() => loading = true);
                            try {
                              final file = await BaknusDriveService.downloadToTemp(
                                  a.fileUrl, a.judul);
                              if (file != null) {
                                final result = await OpenFilex.open(file.path);
                                if (result.type != ResultType.done) {
                                  final url = Uri.tryParse(a.fileUrl.trim());
                                  if (url != null && (url.scheme == 'https' || url.scheme == 'http') && await canLaunchUrl(url)) {
                                    await launchUrl(url,
                                        mode: LaunchMode.externalApplication);
                                  }
                                }
                              } else {
                                final url = Uri.tryParse(a.fileUrl.trim());
                                if (url != null && (url.scheme == 'https' || url.scheme == 'http') && await canLaunchUrl(url)) {
                                  await launchUrl(url,
                                      mode: LaunchMode.externalApplication);
                                }
                              }
                            } catch (_) {
                              final url = Uri.tryParse(a.fileUrl.trim());
                              if (url != null && (url.scheme == 'https' || url.scheme == 'http') && await canLaunchUrl(url)) {
                                await launchUrl(url,
                                    mode: LaunchMode.externalApplication);
                              }
                            } finally {
                              if (ctx.mounted) setModal(() => loading = false);
                            }
                          },
                  ),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: downloading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: kAccent))
                          : const Icon(Icons.download_rounded, size: 16),
                      label: Text(downloading ? 'Mengunduh...' : 'Unduh'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAccent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: (loading || downloading)
                          ? null
                          : () async {
                              setModal(() => downloading = true);
                              try {
                                if (a.fileUrl.isEmpty) {
                                  throw Exception(
                                      'File tidak memiliki URL unduhan');
                                }
                                final fileName =
                                    _getFileNameWithExt(a.fileUrl, a.judul);

                                // Tampilkan notifikasi awal bahwa download sedang berjalan
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx)
                                      .hideCurrentSnackBar();
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Row(
                                        children: [
                                          const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                              child: Text(
                                                  'Sedang mengunduh: $fileName...')),
                                        ],
                                      ),
                                      backgroundColor: kPrimaryDark,
                                      duration: const Duration(seconds: 3),
                                    ),
                                  );
                                }

                                await NotificationService.showImmediate(
                                  id: NotificationService.idFromString(
                                      'download_$fileName'),
                                  title: 'Mengunduh File',
                                  body: 'Sedang mengunduh "$fileName"...',
                                  username: widget.username,
                                );

                                final response =
                                    await http.get(Uri.parse(a.fileUrl));
                                if (response.statusCode != 200) {
                                  throw Exception(
                                      'Gagal mengunduh file (HTTP ${response.statusCode})');
                                }

                                File? savedFile;
                                String locationName = 'Downloads';

                                // 1. Coba folder Downloads publik di Android
                                try {
                                  final downloadsDir =
                                      Directory('/storage/emulated/0/Download');
                                  if (await downloadsDir.exists()) {
                                    final f =
                                        File('${downloadsDir.path}/$fileName');
                                    await f.writeAsBytes(response.bodyBytes);
                                    savedFile = f;
                                    locationName = 'Downloads';
                                  }
                                } catch (_) {}

                                // 2. Coba external storage directory
                                if (savedFile == null) {
                                  try {
                                    final extDir =
                                        await getExternalStorageDirectory();
                                    if (extDir != null) {
                                      final f =
                                          File('${extDir.path}/$fileName');
                                      await f.writeAsBytes(response.bodyBytes);
                                      savedFile = f;
                                      locationName = 'Penyimpanan Eksternal';
                                    }
                                  } catch (_) {}
                                }

                                // 3. Coba app documents directory
                                if (savedFile == null) {
                                  try {
                                    final docDir =
                                        await getApplicationDocumentsDirectory();
                                    final f = File('${docDir.path}/$fileName');
                                    await f.writeAsBytes(response.bodyBytes);
                                    savedFile = f;
                                    locationName = 'Dokumen Aplikasi';
                                  } catch (_) {}
                                }

                                // 4. Fallback ke temporary directory
                                if (savedFile == null) {
                                  final tempDir = await getTemporaryDirectory();
                                  final f = File('${tempDir.path}/$fileName');
                                  await f.writeAsBytes(response.bodyBytes);
                                  savedFile = f;
                                  locationName = 'Penyimpanan Sementara';
                                }

                                await NotificationService.showImmediate(
                                  id: NotificationService.idFromString(
                                      'download_done_$fileName'),
                                  title: 'Unduhan Selesai',
                                  body:
                                      'File "$fileName" berhasil diunduh ke $locationName',
                                  username: widget.username,
                                );

                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx)
                                      .hideCurrentSnackBar();
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Row(
                                        children: [
                                          const Icon(Icons.check_circle_outline,
                                              color: Colors.white, size: 18),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Text(
                                                  'Tersimpan di $locationName: $fileName')),
                                        ],
                                      ),
                                      backgroundColor: Colors.green,
                                      action: SnackBarAction(
                                        label: 'Buka',
                                        textColor: Colors.white,
                                        onPressed: () {
                                          if (savedFile != null) {
                                            OpenFilex.open(savedFile.path);
                                          }
                                        },
                                      ),
                                      duration: const Duration(seconds: 4),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx)
                                      .hideCurrentSnackBar();
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                        content: Text('Gagal unduh: $e'),
                                        backgroundColor: Colors.red),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setModal(() => downloading = false);
                                }
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.share_rounded, size: 16),
                      label: const Text('Bagikan'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAccent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        try {
                          final fileName =
                              _getFileNameWithExt(a.fileUrl, a.judul);
                          final file =
                              await _downloadToTemp(a.fileUrl, fileName);
                          if (file != null) {
                            await SharePlus.instance.share(ShareParams(
                                files: [XFile(file.path)], text: a.judul));
                          } else {
                            await SharePlus.instance.share(
                                ShareParams(text: '${a.judul}\n${a.fileUrl}'));
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                  content: Text('Gagal bagikan: $e'),
                                  backgroundColor: Colors.red),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
              ],

              // Actions: Move, Edit, Delete
              if (_canEdit) ...[
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon:
                          const Icon(Icons.drive_file_move_outlined, size: 16),
                      label: const Text('Pindahkan'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kPrimaryDark,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showMoveDialog([a]);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kAccent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showFileForm(existing: a);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: ctx,
                        builder: (d) => AlertDialog(
                          title: const Text('Hapus File?'),
                          content:
                              Text('File "${a.judul}" akan dihapus permanen.'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(d, false),
                                child: const Text('Batal')),
                            ElevatedButton.icon(
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 16),
                              label: const Text('Hapus'),
                              onPressed: () => Navigator.pop(d, true),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red),
                            ),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      await DataService.deleteArsip(a.id);
                      final folderName =
                          a.kategori.isEmpty ? 'Root (/)' : a.kategori;
                      await NotificationService.notifyUpdate(
                        title: 'File Arsip Dihapus',
                        message:
                            'File "${a.judul}" di folder $folderName telah dihapus oleh ${widget.username}',
                        category: 'arsip',
                        actor: widget.username,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      await _load();
                    },
                    child: const Icon(Icons.delete_outline_rounded, size: 18),
                  ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 110,
                child: Text(label,
                    style: const TextStyle(fontSize: 12, color: kTextLight))),
            const Text(': ', style: TextStyle(fontSize: 12, color: kTextLight)),
            Expanded(
                child: Text(value,
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: kTextDark))),
          ],
        ),
      );

  Widget _fileFormatBadge(String url, String judul) {
    String ext = 'FILE';
    Color badgeColor = Colors.blueGrey;
    IconData iconData = Icons.insert_drive_file_rounded;

    if (judul.contains('.') && !judul.endsWith('.')) {
      ext = judul.split('.').last.toUpperCase();
    } else if (url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      final seg = uri?.pathSegments.lastOrNull ?? '';
      if (seg.contains('.')) {
        ext = seg.split('.').last.toUpperCase();
      }
    }

    if (ext == 'PDF') {
      badgeColor = Colors.red.shade700;
      iconData = Icons.picture_as_pdf_rounded;
    } else if (ext.contains('DOC')) {
      badgeColor = Colors.blue.shade700;
      iconData = Icons.description_rounded;
    } else if (ext.contains('XLS')) {
      badgeColor = Colors.green.shade700;
      iconData = Icons.table_chart_rounded;
    } else if (ext.contains('PPT')) {
      badgeColor = Colors.orange.shade700;
      iconData = Icons.slideshow_rounded;
    } else if (['JPG', 'JPEG', 'PNG', 'WEBP'].contains(ext)) {
      badgeColor = Colors.purple.shade600;
      iconData = Icons.image_rounded;
    } else if (ext == 'ZIP' || ext == 'RAR' || ext == '7Z') {
      badgeColor = Colors.amber.shade800;
      iconData = Icons.archive_rounded;
    } else if (ext == 'TXT') {
      badgeColor = Colors.blueGrey.shade700;
      iconData = Icons.text_snippet_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: badgeColor.withAlpha(25),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: badgeColor.withAlpha(80)),
      ),
      child: Column(
        children: [
          Icon(iconData, color: badgeColor, size: 22),
          const SizedBox(height: 2),
          Text(ext,
              style: TextStyle(
                  fontSize: 9, fontWeight: FontWeight.bold, color: badgeColor)),
        ],
      ),
    );
  }

  String _getFileNameWithExt(String url, String judul) {
    if (judul.contains('.') && !judul.endsWith('.')) return judul;
    final uri = Uri.tryParse(url);
    final seg = uri?.pathSegments.lastOrNull ?? '';
    final ext = seg.contains('.') ? '.${seg.split('.').last}' : '';
    if (ext.isNotEmpty && !judul.endsWith(ext)) return '$judul$ext';
    return judul;
  }

  Future<File?> _downloadToTemp(String url, String fileName) async {
    return await BaknusDriveService.downloadToTemp(url, fileName);
  }

  // ── UI BUILD ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final subfolders = _currentSubfolders;
    final files = _currentFiles;
    final bool isEmpty = subfolders.isEmpty && files.isEmpty;

    return PopScope(
      canPop: _currentPath.isEmpty && !_isSelectionMode,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isSelectionMode) {
          setState(() => _isSelectionMode = false);
          _clearSelection();
          return;
        }
        if (_currentPath.isNotEmpty) {
          _goUp();
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar:
            _isSelectionMode ? _buildSelectionAppBar() : _buildNormalAppBar(),
        body: Column(
          children: [
            // Breadcrumb Navigation
            _buildBreadcrumbsBar(isDark: isDark, primary: primary),

            // Search and View Controls Bar
            _buildToolbar(isDark: isDark, primary: primary),

            // Main Content
            Expanded(
              child: _loading
                  ? Center(child: CircularProgressIndicator(color: primary))
                  : RefreshIndicator(
                      onRefresh: () async {
                        await SyncService.checkAndSync();
                        await _load();
                      },
                      color: primary,
                      child: isEmpty
                          ? _buildEmptyState(isDark: isDark)
                          : _viewMode == ViewMode.list
                              ? _buildListView(subfolders, files,
                                  isDark: isDark, primary: primary)
                              : _buildGridView(subfolders, files,
                                  isDark: isDark, primary: primary),
                    ),
            ),

            // Bottom Clipboard Bar
            if (_clipboardMode != ClipboardMode.none)
              _buildClipboardBar(isDark: isDark, primary: primary),
          ],
        ),
        floatingActionButton: _canEdit && !_isSelectionMode
            ? _buildFloatingActionButtons(isDark: isDark, primary: primary)
            : null,
      ),
    );
  }

  // Normal App Bar
  AppBar _buildNormalAppBar() {
    return AppBar(
      title: Text(_currentPath.isEmpty
          ? LocalizationService.tr('nav_arsip')
          : _currentPath.split('/').last),
      automaticallyImplyLeading: false,
      leading: _currentPath.isNotEmpty
          ? IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              tooltip: LocalizationService.tr('btn_back'),
              onPressed: _goUp,
            )
          : null,
      actions: [
        IconButton(
          icon: Icon(_viewMode == ViewMode.list
              ? Icons.grid_view_rounded
              : Icons.view_list_rounded),
          tooltip:
              _viewMode == ViewMode.list ? 'Tampilan Grid' : 'Tampilan List',
          onPressed: () => setState(() => _viewMode =
              _viewMode == ViewMode.list ? ViewMode.grid : ViewMode.list),
        ),
        PopupMenuButton<SortMode>(
          icon: const Icon(Icons.sort_rounded),
          tooltip: 'Urutkan File',
          onSelected: (m) => setState(() => _sortMode = m),
          itemBuilder: (ctx) => [
            const PopupMenuItem(
              value: SortMode.dateNewest,
              child: Row(
                children: [
                  Icon(Icons.calendar_month_rounded, size: 16, color: kAccent),
                  SizedBox(width: 10),
                  Text('Terbaru'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: SortMode.dateOldest,
              child: Row(
                children: [
                  Icon(Icons.history_rounded, size: 16, color: kTextMid),
                  SizedBox(width: 10),
                  Text('Terlama'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: SortMode.nameAsc,
              child: Row(
                children: [
                  Icon(Icons.sort_by_alpha_rounded, size: 16, color: kAccent),
                  SizedBox(width: 10),
                  Text('Nama (A - Z)'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: SortMode.nameDesc,
              child: Row(
                children: [
                  Icon(Icons.sort_by_alpha_rounded, size: 16, color: kAccent),
                  SizedBox(width: 10),
                  Text('Nama (Z - A)'),
                ],
              ),
            ),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.archive_outlined),
          tooltip: 'Download / Arsip ke ZIP',
          onPressed: _promptExportZipOptions,
        ),
        IconButton(
          icon: const Icon(Icons.checklist_rounded),
          tooltip: 'Pilih Banyak',
          onPressed: () => setState(() => _isSelectionMode = true),
        ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Segarkan',
          onPressed: _load,
        ),
      ],
    );
  }

  // Selection Mode App Bar
  AppBar _buildSelectionAppBar() {
    return AppBar(
      backgroundColor: kPrimaryDark,
      leading: IconButton(
        icon: const Icon(Icons.close_rounded),
        onPressed: _clearSelection,
      ),
      title:
          Text('$_selectedCount Dipilih', style: const TextStyle(fontSize: 16)),
      actions: [
        IconButton(
          icon: const Icon(Icons.select_all_rounded),
          tooltip: 'Pilih Semua',
          onPressed: _selectAll,
        ),
        if (_selectedCount > 0)
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            tooltip: 'Download ZIP Pilihan',
            onPressed: _archiveSelectedToZip,
          ),
        if (_selectedCount > 0 && _canEdit)
          IconButton(
            icon: const Icon(Icons.drive_file_move_outlined),
            tooltip: 'Pindahkan ke Folder',
            onPressed: () {
              final files = _allArsip
                  .where((a) => _selectedFileIds.contains(a.id))
                  .toList();
              final folders = _selectedFolderPaths.toList();
              _showMoveDialog(files, foldersToMove: folders);
            },
          ),
        if (_selectedFileIds.isNotEmpty) ...[
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            tooltip: 'Kompres ke ZIP',
            onPressed: _archiveSelectedToZip,
          ),
          IconButton(
            icon: const Icon(Icons.content_copy_rounded),
            tooltip: 'Salin',
            onPressed: _copySelected,
          ),
          if (_canEdit)
            IconButton(
              icon: const Icon(Icons.content_cut_rounded),
              tooltip: 'Potong (Move)',
              onPressed: _cutSelected,
            ),
        ],
        if (_canEdit && _selectedCount > 0)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded,
                color: Colors.redAccent),
            tooltip: 'Hapus',
            onPressed: _deleteSelected,
          ),
      ],
    );
  }

  // Breadcrumb Path Bar
  Widget _buildBreadcrumbsBar({bool isDark = false, Color primary = kAccent}) {
    final segments = _pathSegments;
    return Container(
      width: double.infinity,
      color: isDark ? const Color(0xFF141D2E) : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (_currentPath.isNotEmpty) ...[
              IconButton(
                icon:
                    Icon(Icons.arrow_upward_rounded, size: 18, color: primary),
                tooltip: 'Naik 1 Tingkat',
                onPressed: _goUp,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
              const SizedBox(width: 4),
            ],
            InkWell(
              onTap: () => _navigateToPath(''),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _currentPath.isEmpty
                      ? primary.withAlpha(isDark ? 40 : 20)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Icon(Icons.home_rounded,
                        size: 16,
                        color: _currentPath.isEmpty
                            ? primary
                            : (isDark ? const Color(0xFF94A3B8) : kTextMid)),
                    const SizedBox(width: 4),
                    Text(
                      'Root',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _currentPath.isEmpty
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: _currentPath.isEmpty
                            ? primary
                            : (isDark ? Colors.white : kTextDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (int i = 0; i < segments.length; i++) ...[
              Icon(Icons.chevron_right,
                  size: 16,
                  color: isDark ? const Color(0xFF64748B) : kTextLight),
              InkWell(
                onTap: () =>
                    _navigateToPath(segments.sublist(0, i + 1).join('/')),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: i == segments.length - 1
                        ? primary.withAlpha(isDark ? 40 : 20)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    segments[i],
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: i == segments.length - 1
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: i == segments.length - 1
                          ? primary
                          : (isDark ? Colors.white : kTextDark),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Toolbar (Search, Filter, Sort)
  Widget _buildToolbar({bool isDark = false, Color primary = kAccent}) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141D2E) : Colors.white,
        border: isDark
            ? const Border(bottom: BorderSide(color: Color(0xFF243452)))
            : null,
      ),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 40,
              child: TextField(
                onChanged: (val) => setState(() => _search = val),
                decoration: InputDecoration(
                  hintText: 'Cari dalam folder ini...',
                  hintStyle: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? const Color(0xFF64748B)
                          : Colors.grey.shade400),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  contentPadding: EdgeInsets.zero,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0E1626) : kBg,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: isDark
                          ? const BorderSide(color: Color(0xFF243452))
                          : BorderSide.none),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: isDark
                          ? const BorderSide(color: Color(0xFF243452))
                          : BorderSide.none),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(
                _sortMode == SortMode.dateNewest
                    ? Icons.sort_rounded
                    : Icons.filter_list_rounded,
                color: primary),
            tooltip: 'Ganti Urutan',
            onPressed: () {
              setState(() {
                if (_sortMode == SortMode.dateNewest) {
                  _sortMode = SortMode.nameAsc;
                } else if (_sortMode == SortMode.nameAsc) {
                  _sortMode = SortMode.dateOldest;
                } else {
                  _sortMode = SortMode.dateNewest;
                }
              });
            },
          ),
        ],
      ),
    );
  }

  // Clipboard Bottom Bar
  Widget _buildClipboardBar({bool isDark = false, Color primary = kAccent}) {
    final count = _clipboardFiles.length + _clipboardFolders.length;
    final isCut = _clipboardMode == ClipboardMode.cut;
    return Container(
      color: isCut
          ? Colors.orange.shade900
          : (isDark ? const Color(0xFF0D1424) : kPrimaryDark),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Icon(isCut ? Icons.content_cut_rounded : Icons.content_copy_rounded,
                color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$count item ${isCut ? "akan dipindahkan" : "disalin"} ke ${_currentPath.isEmpty ? "Root" : _currentPath}',
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12),
              ),
            ),
            ElevatedButton(
              onPressed: _pasteClipboard,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: isCut
                    ? Colors.orange.shade900
                    : (isDark ? Colors.black : kPrimaryDark),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Tempel',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            ),
            const SizedBox(width: 6),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 18),
              onPressed: _cancelClipboard,
              tooltip: 'Batal',
            ),
          ],
        ),
      ),
    );
  }

  // List View Mode
  Widget _buildListView(List<String> subfolders, List<Arsip> files,
      {bool isDark = false, Color primary = kAccent}) {
    final cardBg = isDark ? const Color(0xFF141D2E) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF243452) : const Color(0xFFE2E8F0);
    final textTitle = isDark ? Colors.white : kTextDark;
    final textMuted = isDark ? const Color(0xFF64748B) : kTextLight;
    final textSub = isDark ? const Color(0xFF94A3B8) : kTextMid;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      children: [
        // Subfolders
        if (subfolders.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('FOLDER',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: textMuted,
                    letterSpacing: 0.5)),
          ),
          ...subfolders.map((path) {
            final folderName = path.split('/').last;
            final isSelected = _selectedFolderPaths.contains(path);
            final childCount = _allArsip
                .where((a) =>
                    (a.kategori == path || a.kategori.startsWith('$path/')) &&
                    a.keterangan != '__folder__' &&
                    a.nomorSurat != '__dir__')
                .length;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color:
                    isSelected ? primary.withAlpha(isDark ? 45 : 20) : cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isSelected ? primary : cardBorder),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                            color: kPrimary.withAlpha(40),
                            blurRadius: 4,
                            offset: const Offset(0, 1))
                      ],
              ),
              child: ListTile(
                onTap: () {
                  if (_isSelectionMode) {
                    _toggleFolderSelection(path);
                  } else {
                    _navigateToPath(path);
                  }
                },
                onLongPress: () => _toggleFolderSelection(path),
                leading: _isSelectionMode
                    ? Checkbox(
                        value: isSelected,
                        activeColor: primary,
                        onChanged: (_) => _toggleFolderSelection(path),
                      )
                    : Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                            color: primary.withAlpha(isDark ? 40 : 25),
                            borderRadius: BorderRadius.circular(10)),
                        child: Icon(Icons.folder_rounded,
                            color: primary, size: 24),
                      ),
                title: Text(folderName,
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: textTitle)),
                subtitle: Text('$childCount item di dalamnya',
                    style: TextStyle(fontSize: 11, color: textMuted)),
                trailing: _isSelectionMode
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_canEdit)
                            PopupMenuButton<String>(
                              icon: Icon(Icons.more_vert,
                                  size: 18, color: textMuted),
                              onSelected: (val) async {
                                if (val == 'move') {
                                  _showMoveDialog([], foldersToMove: [path]);
                                }
                                if (val == 'rename') {
                                  _showRenameFolderDialog(path);
                                }
                                if (val == 'delete') {
                                  _selectedFolderPaths.add(path);
                                  await _deleteSelected();
                                }
                              },
                              itemBuilder: (ctx) => [
                                const PopupMenuItem(
                                  value: 'move',
                                  child: Row(
                                    children: [
                                      Icon(Icons.drive_file_move_outlined,
                                          size: 16, color: kPrimaryDark),
                                      SizedBox(width: 8),
                                      Text('Pindahkan Folder'),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'rename',
                                  child: Row(
                                    children: [
                                      Icon(Icons.edit_outlined,
                                          size: 16, color: kAccent),
                                      SizedBox(width: 8),
                                      Text('Ganti Nama'),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(Icons.delete_outline_rounded,
                                          size: 16, color: Colors.red),
                                      SizedBox(width: 8),
                                      Text('Hapus Folder',
                                          style: TextStyle(color: Colors.red)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          Icon(Icons.chevron_right, color: textMuted, size: 18),
                        ],
                      ),
              ),
            );
          }),
          const SizedBox(height: 12),
        ],

        // Files
        if (files.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('DOKUMEN & FILE',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: textMuted,
                    letterSpacing: 0.5)),
          ),
          ...files.map((a) {
            final isSelected = _selectedFileIds.contains(a.id);
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color:
                    isSelected ? primary.withAlpha(isDark ? 45 : 20) : cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isSelected ? primary : cardBorder),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                            color: kPrimary.withAlpha(40),
                            blurRadius: 4,
                            offset: const Offset(0, 1))
                      ],
              ),
              child: ListTile(
                onTap: () {
                  if (_isSelectionMode) {
                    _toggleFileSelection(a.id);
                  } else {
                    _showFileDetail(a);
                  }
                },
                onLongPress: () => _toggleFileSelection(a.id),
                leading: _isSelectionMode
                    ? Checkbox(
                        value: isSelected,
                        activeColor: primary,
                        onChanged: (_) => _toggleFileSelection(a.id),
                      )
                    : _fileFormatBadge(a.fileUrl, a.judul),
                title: Text(a.judul,
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: textTitle),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  [
                    if (a.nomorSurat.isNotEmpty) 'No. ${a.nomorSurat}',
                    DateFormat('dd MMM yyyy', 'id').format(a.tanggal),
                    if (a.pembuatId.isNotEmpty)
                      'Oleh: ${AuthService.getDisplayName(a.pembuatId)}',
                    if (a.keterangan.isNotEmpty) a.keterangan,
                  ].join(' • '),
                  style: TextStyle(fontSize: 11, color: textSub),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Icon(Icons.chevron_right, color: textMuted, size: 18),
              ),
            );
          }),
        ],
      ],
    );
  }

  // Grid View Mode
  Widget _buildGridView(List<String> subfolders, List<Arsip> files,
      {bool isDark = false, Color primary = kAccent}) {
    final cardBg = isDark ? const Color(0xFF141D2E) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF243452) : const Color(0xFFE2E8F0);
    final textTitle = isDark ? Colors.white : kTextDark;
    final textMuted = isDark ? const Color(0xFF64748B) : kTextLight;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (subfolders.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text('FOLDER',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: textMuted,
                      letterSpacing: 0.5)),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.9,
              ),
              delegate: SliverChildBuilderDelegate(
                (ctx, idx) {
                  final path = subfolders[idx];
                  final folderName = path.split('/').last;
                  final isSelected = _selectedFolderPaths.contains(path);
                  final childCount = _allArsip
                      .where((a) =>
                          (a.kategori == path ||
                              a.kategori.startsWith('$path/')) &&
                          a.keterangan != '__folder__' &&
                          a.nomorSurat != '__dir__')
                      .length;
                  return InkWell(
                    onTap: () {
                      if (_isSelectionMode) {
                        _toggleFolderSelection(path);
                      } else {
                        _navigateToPath(path);
                      }
                    },
                    onLongPress: () => _toggleFolderSelection(path),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? primary.withAlpha(isDark ? 45 : 25)
                            : cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: isSelected ? primary : cardBorder,
                            width: 1.5),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                    color: kPrimary.withAlpha(40),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1))
                              ],
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.folder_rounded, color: primary, size: 36),
                          const SizedBox(height: 6),
                          Text(
                            folderName,
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: textTitle),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                          Text('$childCount file',
                              style: TextStyle(fontSize: 10, color: textMuted)),
                        ],
                      ),
                    ),
                  );
                },
                childCount: subfolders.length,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
        if (files.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Text('DOKUMEN & FILE',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: textMuted,
                      letterSpacing: 0.5)),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.85,
              ),
              delegate: SliverChildBuilderDelegate(
                (ctx, idx) {
                  final a = files[idx];
                  final isSelected = _selectedFileIds.contains(a.id);
                  return InkWell(
                    onTap: () {
                      if (_isSelectionMode) {
                        _toggleFileSelection(a.id);
                      } else {
                        _showFileDetail(a);
                      }
                    },
                    onLongPress: () => _toggleFileSelection(a.id),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? primary.withAlpha(isDark ? 45 : 25)
                            : cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: isSelected ? primary : cardBorder,
                            width: 1.5),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                    color: kPrimary.withAlpha(40),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1))
                              ],
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _fileFormatBadge(a.fileUrl, a.judul),
                          const SizedBox(height: 6),
                          Text(
                            a.judul,
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                                color: textTitle),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                },
                childCount: files.length,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 88)),
        ],
      ],
    );
  }

  Widget _buildEmptyState({bool isDark = false}) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_open_rounded,
                    size: 64, color: isDark ? const Color(0xFF64748B) : kTextLight),
                const SizedBox(height: 12),
                Text(
                  _search.isNotEmpty
                      ? 'Tidak ada hasil untuk "$_search"'
                      : 'Folder ini masih kosong',
                  style: TextStyle(
                      fontSize: 15,
                      color: isDark ? const Color(0xFF94A3B8) : kTextMid,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                    'Gunakan tombol + di bawah untuk membuat folder atau upload file',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? const Color(0xFF64748B) : kTextLight)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingActionButtons(
      {bool isDark = false, Color primary = kAccent}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton.small(
          heroTag: 'fab_folder',
          onPressed: _showCreateFolderDialog,
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          foregroundColor: isDark ? primary : kAccent,
          tooltip: 'Buat Folder Baru',
          child: const Icon(Icons.create_new_folder_rounded),
        ),
        const SizedBox(height: 10),
        FloatingActionButton(
          heroTag: 'fab_file',
          onPressed: () => _showFileForm(),
          backgroundColor: primary,
          elevation: 4,
          shape: const CircleBorder(),
          tooltip: 'Tambah File',
          child: Icon(Icons.add_rounded,
              size: 28,
              color: isDark ? Colors.black : Colors.white),
        ),
      ],
    );
  }
}
