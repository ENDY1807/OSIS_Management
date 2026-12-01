import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/app_settings_service.dart';
import '../services/auth_service.dart';
import '../services/localization_service.dart';
import '../services/data_service.dart';
import '../services/sync_service.dart';
import '../widgets/color_wheel_picker.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  // 1. Branding Controllers
  final _appNameCtrl = TextEditingController();
  final _appSubtitleCtrl = TextEditingController();
  final _logoUrlCtrl = TextEditingController();
  Color _selectedAccent = const Color(0xFF00B4D8);
  final _hexColorCtrl = TextEditingController();
  List<String> _selectedLanguages = ['id', 'en'];

  // Form Builder Module & Fields State
  String _selectedConfigModule = 'laporan';
  Map<String, List<AppCustomInputField>> _customFieldsMap = {};

  // 2. Tata Tertib & Poin Controllers
  final _sp1Ctrl = TextEditingController();
  final _sp2Ctrl = TextEditingController();
  final _sp3Ctrl = TextEditingController();
  final _skorsingCtrl = TextEditingController();

  // 3. Proker & Laporan Lists
  List<String> _sekbidList = [];
  List<String> _laporanCategories = [];
  List<String> _laporanFields = [];

  // 4. Arsip Controllers & Lists
  final _arsipMaxMbCtrl = TextEditingController();
  List<String> _arsipFolders = [];
  List<String> _arsipAllowedExts = [];

  // 5. Tata Tertib & Pelanggaran Lists
  List<String> _pelanggaranFields = [];

  // 6. Kas OSIS Controllers
  final _kasIuranCtrl = TextEditingController();
  final _kasTargetSaldoCtrl = TextEditingController();
  final _kasAturanCtrl = TextEditingController();

  bool _saving = false;
  bool _isSyncing = false;
  StreamSubscription<String>? _dataSub;
  List<AppAccount> _accounts = [];
  List<SekbidItem> _sekbidItems = [];
  bool _loadingSekbid = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 7, vsync: this);

    _loadCurrentConfigs();
    _loadAccounts();
    _loadSekbidItems();

    _dataSub = DataService.onDataChanged.listen((table) {
      if (table == 'accounts' || table == 'app_settings' || table == 'sekbid' || table == 'all') {
        if (mounted && !_saving) {
          final currentColor = _selectedAccent;
          _loadCurrentConfigs();
          if (DateTime.now().difference(AppSettingsService.lastLocallyModifiedAt).inSeconds < 5) {
            _selectedAccent = currentColor;
            _hexColorCtrl.text = '#${currentColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
          }
          _loadAccounts();
          _loadSekbidItems();
        }
      }
    });
  }

  Future<void> _loadSekbidItems() async {
    if (!mounted) return;
    setState(() => _loadingSekbid = true);
    try {
      final items = await DataService.getSekbidTable();
      if (mounted) {
        setState(() {
          _sekbidItems = items;
          _sekbidList = items.map((e) => e.id).toList();
          _loadingSekbid = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSekbid = false);
    }
  }

  void _loadCurrentConfigs() {
    _appNameCtrl.text = AppSettingsService.appNameNotifier.value;
    _appSubtitleCtrl.text = AppSettingsService.appSubtitleNotifier.value;
    _logoUrlCtrl.text = AppSettingsService.logoUrlNotifier.value;
    _selectedAccent = AppSettingsService.accentColorNotifier.value;
    _hexColorCtrl.text = '#${_selectedAccent.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    _selectedLanguages = List<String>.from(AppSettingsService.enabledLanguagesNotifier.value);

    _customFieldsMap = {
      'laporan': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['laporan'] ?? []),
      'proker': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['proker'] ?? []),
      'pelanggaran': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['pelanggaran'] ?? []),
      'rekap': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['rekap'] ?? []),
      'arsip': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['arsip'] ?? []),
      'kebaikan': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['kebaikan'] ?? []),
      'agenda': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['agenda'] ?? []),
      'inventaris': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['inventaris'] ?? []),
      'pengumuman': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['pengumuman'] ?? []),
      'dokumentasi': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['dokumentasi'] ?? []),
      'kas': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['kas'] ?? []),
      'pengurus': List<AppCustomInputField>.from(AppSettingsService.customFieldsNotifier.value['pengurus'] ?? []),
    };

    _sp1Ctrl.text = AppSettingsService.sp1ThresholdNotifier.value.toString();
    _sp2Ctrl.text = AppSettingsService.sp2ThresholdNotifier.value.toString();
    _sp3Ctrl.text = AppSettingsService.sp3ThresholdNotifier.value.toString();
    _skorsingCtrl.text = AppSettingsService.skorsingThresholdNotifier.value.toString();
    _pelanggaranFields = List<String>.from(AppSettingsService.pelanggaranFieldsNotifier.value);

    _sekbidList = List<String>.from(AppSettingsService.sekbidListNotifier.value);
    _laporanCategories = List<String>.from(AppSettingsService.laporanCategoriesNotifier.value);
    _laporanFields = List<String>.from(AppSettingsService.laporanFieldsNotifier.value);

    _arsipMaxMbCtrl.text = AppSettingsService.arsipMaxMbNotifier.value.toString();
    _arsipFolders = List<String>.from(AppSettingsService.arsipFoldersNotifier.value);
    _arsipAllowedExts = List<String>.from(AppSettingsService.arsipAllowedExtsNotifier.value);

    // Kas OSIS Config
    _kasIuranCtrl.text = AppSettingsService.kasDefaultIuranNotifier.value.toString();
    _kasTargetSaldoCtrl.text = AppSettingsService.kasTargetSaldoNotifier.value.toString();
    _kasAturanCtrl.text = AppSettingsService.kasAturanNotifier.value;
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _appNameCtrl.dispose();
    _appSubtitleCtrl.dispose();
    _logoUrlCtrl.dispose();
    _hexColorCtrl.dispose();

    _sp1Ctrl.dispose();
    _sp2Ctrl.dispose();
    _sp3Ctrl.dispose();
    _skorsingCtrl.dispose();

    _arsipMaxMbCtrl.dispose();

    _kasIuranCtrl.dispose();
    _kasTargetSaldoCtrl.dispose();
    _kasAturanCtrl.dispose();

    _dataSub?.cancel();
    super.dispose();
  }

  void _loadAccounts() {
    if (!mounted) return;
    setState(() => _accounts = AuthService.allAccounts);
  }

  void _onColorChanged(Color color) {
    setState(() {
      _selectedAccent = color;
      _hexColorCtrl.text = '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    });
    AppSettingsService.setAccentColor(color, syncCloud: true);
  }

  Future<void> _saveAllConfigs() async {
    setState(() => _saving = true);

    // 1. Simpan Branding
    await AppSettingsService.setAppBranding(
      name: _appNameCtrl.text.trim(),
      subtitle: _appSubtitleCtrl.text.trim(),
      logoUrl: _logoUrlCtrl.text.trim(),
      globalColor: _selectedAccent,
      enabledLanguages: _selectedLanguages.isEmpty ? ['id'] : _selectedLanguages,
    );

    // 2. Simpan Kas OSIS Config
    await AppSettingsService.saveKasConfig(
      defaultIuran: int.tryParse(_kasIuranCtrl.text.trim()),
      targetSaldo: int.tryParse(_kasTargetSaldoCtrl.text.trim()),
      aturan: _kasAturanCtrl.text.trim(),
    );

    // 3. Simpan Konfigurasi Lainnya
    await AppSettingsService.saveAdminConfigs(
      sp1: int.tryParse(_sp1Ctrl.text.trim()),
      sp2: int.tryParse(_sp2Ctrl.text.trim()),
      sp3: int.tryParse(_sp3Ctrl.text.trim()),
      skorsing: int.tryParse(_skorsingCtrl.text.trim()),
      pelanggaranFields: _pelanggaranFields,
      arsipMaxMb: int.tryParse(_arsipMaxMbCtrl.text.trim()),
      arsipFolders: _arsipFolders,
      arsipAllowedExts: _arsipAllowedExts,
      sekbidList: _sekbidList,
      laporanCategories: _laporanCategories,
      laporanFields: _laporanFields,
      customFields: _customFieldsMap,
    );

    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(LocalizationService.tr('msg_saved'))),
          ],
        ),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _syncAccountsCloud() async {
    setState(() => _isSyncing = true);
    final success = await AuthService.syncWithSupabase();
    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _loadAccounts();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? 'Berhasil sinkronisasi akun dengan Supabase' : 'Gagal sinkronisasi atau offline'),
        backgroundColor: success ? Colors.green : Colors.orange,
      ),
    );
  }

  void _showAddOrEditAccountDialog([AppAccount? existing]) {
    final userC = TextEditingController(text: existing?.username);
    final nameC = TextEditingController(text: existing?.displayName);
    final passC = TextEditingController(text: existing?.password);
    String selectedRole = existing?.role ?? 'SEKBID';
    bool obscure = true;

    final roles = ['ADMIN', 'KEPALA_SEKOLAH', 'PEMBINA', 'KESISWAAN', 'KETUA', 'WAKIL', 'SEKRETARIS', 'BENDAHARA', 'SEKBID', 'VIEWER', 'USER'];

    String roleLabel(String r) {
      switch (r) {
        case 'ADMIN': return 'ADMIN • Super Admin (Akses Penuh)';
        case 'KEPALA_SEKOLAH':
        case 'KEPSEK': return 'KEPALA SEKOLAH • Pimpinan Eksekutif Tertinggi';
        case 'PEMBINA': return 'PEMBINA • Pembina OSIS';
        case 'KESISWAAN': return 'KESISWAAN • Staf Kesiswaan';
        case 'KETUA': return 'KETUA • Ketua OSIS';
        case 'WAKIL': return 'WAKIL • Wakil Ketua OSIS';
        case 'SEKRETARIS': return 'SEKRETARIS • Sekretaris OSIS';
        case 'BENDAHARA': return 'BENDAHARA • Bendahara OSIS';
        case 'SEKBID': return 'SEKBID • Seksi Bidang OSIS';
        case 'VIEWER':
        case 'USER': return 'VIEWER • User (Hanya Melihat Saja)';
        default: return r;
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existing == null ? 'Tambah Akun Baru' : 'Edit Akun ${existing.username}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (existing == null)
                  TextField(
                    controller: userC,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Username (Huruf Kapital)',
                      hintText: 'Masukkan username baru',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameC,
                  decoration: const InputDecoration(
                    labelText: 'Nama Tampilan / Jabatan Lengkap',
                    hintText: 'Masukkan nama tampilan atau jabatan',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passC,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'Password Akun',
                    hintText: 'Masukkan password akun',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                      onPressed: () => setD(() => obscure = !obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: roles.contains(selectedRole) ? selectedRole : 'SEKBID',
                  decoration: const InputDecoration(
                    labelText: 'Hak Akses (Role)',
                    prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                  ),
                  isExpanded: true,
                  items: roles.map((r) => DropdownMenuItem(
                    value: r,
                    child: Text(roleLabel(r), style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
                  )).toList(),
                  onChanged: (v) => setD(() => selectedRole = v ?? 'SEKBID'),
                ),
              ],
            ),
          ),

          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(LocalizationService.tr('btn_cancel'))),
            ElevatedButton(
              onPressed: () async {
                final uname = existing?.username ?? userC.text.trim();
                final pwd = passC.text.trim();
                final dName = nameC.text.trim();
                if (uname.isEmpty || pwd.isEmpty) return;

                final acc = AppAccount(
                  username: uname,
                  password: pwd,
                  role: selectedRole,
                  displayName: dName.isEmpty ? uname : dName,
                );

                await AuthService.saveAccount(acc);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _loadAccounts();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Akun berhasil disimpan'), backgroundColor: Colors.green),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text(LocalizationService.tr('btn_save'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteAccountDialog(AppAccount acc) {
    if (acc.username == 'ADMIN') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Akun master ADMIN tidak dapat dihapus'), backgroundColor: Colors.red),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus Akun ${acc.username}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(LocalizationService.tr('btn_cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await AuthService.deleteAccount(acc.username);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              _loadAccounts();
            },
            child: Text(LocalizationService.tr('btn_delete')),
          ),
        ],
      ),
    );
  }

  void _showAddChipDialog(String title, ValueChanged<String> onAdd) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tambah $title'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(hintText: 'Masukkan nama $title'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(LocalizationService.tr('btn_cancel'))),
          ElevatedButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isNotEmpty) {
                onAdd(text);
                Navigator.pop(ctx);
              }
            },
            child: Text(LocalizationService.tr('btn_save')),
          ),
        ],
      ),
    );
  }

  Future<void> _handleRefresh() async {
    await SyncService.checkAndSync();
    await AppSettingsService.init();
    _loadCurrentConfigs();
    _loadAccounts();
    await _loadSekbidItems();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(LocalizationService.tr('admin_config')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ElevatedButton.icon(
              onPressed: _saving ? null : _saveAllConfigs,
              icon: _saving ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: isDark ? Colors.white : theme.colorScheme.primary, strokeWidth: 2)) : const Icon(Icons.cloud_upload_rounded, size: 18),
              label: Text(_saving ? '...' : LocalizationService.tr('btn_save_changes'), style: const TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: EdgeInsets.zero,
          labelPadding: const EdgeInsets.symmetric(horizontal: 14),
          labelColor: isDark ? Colors.white : primary,
          unselectedLabelColor: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          indicatorColor: isDark ? Colors.white : primary,
          tabs: [
            Tab(text: LocalizationService.txt('Branding & Warna', 'Branding & Color'), icon: const Icon(Icons.palette_outlined, size: 18)),
            Tab(text: LocalizationService.txt('Konfigurasi Input', 'Input Config'), icon: const Icon(Icons.tune_rounded, size: 18)),
            Tab(text: LocalizationService.txt('Kas OSIS', 'Treasury'), icon: const Icon(Icons.account_balance_wallet_outlined, size: 18)),
            Tab(text: LocalizationService.txt('Tata Tertib', 'Discipline Rules'), icon: const Icon(Icons.warning_amber_rounded, size: 18)),
            Tab(text: LocalizationService.txt('Proker & Sekbid', 'Work Plan & Divisions'), icon: const Icon(Icons.assignment_outlined, size: 18)),
            Tab(text: LocalizationService.txt('Arsip & Berkas', 'Archive & Files'), icon: const Icon(Icons.folder_outlined, size: 18)),
            Tab(text: LocalizationService.txt('Akun Pengguna', 'User Accounts'), icon: const Icon(Icons.manage_accounts_outlined, size: 18)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildBrandingTab(theme, isDark, primary)),
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildKonfigurasiInputTab(theme, isDark, primary)),
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildKasConfigTab(theme, isDark, primary)),
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildTataTertibTab(theme, isDark, primary)),
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildProkerLaporanTab(theme, isDark, primary)),
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildArsipTab(theme, isDark, primary)),
          RefreshIndicator(onRefresh: _handleRefresh, color: primary, child: _buildAccountsTab(theme, isDark, primary)),
        ],
      ),
    );
  }

  Future<void> _pickLogoFile() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.image,
      );
      if (res != null && res.files.isNotEmpty) {
        final file = res.files.first;
        final bytes = await file.readAsBytes();
        final ext = file.extension?.toLowerCase() ?? 'png';
        final base64String = base64Encode(bytes);
        final dataUrl = 'data:image/$ext;base64,$base64String';
        setState(() {
          _logoUrlCtrl.text = dataUrl;
        });
          AppSettingsService.setLogoUrl(dataUrl);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, color: Colors.white),
                    SizedBox(width: 10),
                    Expanded(child: Text('Logo berhasil diunggah dan disimpan!')),
                  ],
                ),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih gambar logo: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _clearLogo() {
    setState(() {
      _logoUrlCtrl.text = '';
    });
    AppSettingsService.setLogoUrl('');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logo dikembalikan ke bawaan')),
      );
    }
  }

  void _showAddOrEditCustomFieldDialog({AppCustomInputField? existing}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    InputFieldType selectedType = existing?.type ?? InputFieldType.text;
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final placeholderCtrl = TextEditingController(text: existing?.placeholder ?? '');
    bool isRequired = existing?.isRequired ?? false;
    final options = List<String>.from(existing?.options ?? []);
    final newOptionCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(existing == null ? Icons.add_circle_outline_rounded : Icons.edit_note_rounded, color: _selectedAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    existing == null ? 'Tambah Kolom Input Baru' : 'Edit Kolom ${existing.label}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: MediaQuery.of(context).size.width * 0.9,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Step 1: Pilih Tipe Input
                    Text(
                      '1. PILIH TIPE INPUT',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _selectedAccent, letterSpacing: 0.8),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _typeChoiceChip(
                          icon: Icons.text_fields_rounded,
                          label: 'Teks (Text)',
                          type: InputFieldType.text,
                          selectedType: selectedType,
                          onSelect: (t) => setD(() => selectedType = t),
                          isDark: isDark,
                        ),
                        _typeChoiceChip(
                          icon: Icons.arrow_drop_down_circle_outlined,
                          label: 'Dropdown',
                          type: InputFieldType.dropdown,
                          selectedType: selectedType,
                          onSelect: (t) => setD(() => selectedType = t),
                          isDark: isDark,
                        ),
                        _typeChoiceChip(
                          icon: Icons.check_circle_outline_rounded,
                          label: 'Select Pilihan',
                          type: InputFieldType.select,
                          selectedType: selectedType,
                          onSelect: (t) => setD(() => selectedType = t),
                          isDark: isDark,
                        ),
                        _typeChoiceChip(
                          icon: Icons.calendar_today_rounded,
                          label: 'Tanggal (Date)',
                          type: InputFieldType.date,
                          selectedType: selectedType,
                          onSelect: (t) => setD(() => selectedType = t),
                          isDark: isDark,
                        ),
                        _typeChoiceChip(
                          icon: Icons.attach_file_rounded,
                          label: 'File / Berkas',
                          type: InputFieldType.file,
                          selectedType: selectedType,
                          onSelect: (t) => setD(() => selectedType = t),
                          isDark: isDark,
                        ),
                        _typeChoiceChip(
                          icon: Icons.pin_outlined,
                          label: 'Angka (Number)',
                          type: InputFieldType.number,
                          selectedType: selectedType,
                          onSelect: (t) => setD(() => selectedType = t),
                          isDark: isDark,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Step 2: Detail Kolom
                    Text(
                      '2. PENGATURAN KOLOM INPUT',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _selectedAccent, letterSpacing: 0.8),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: labelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Label Kolom Input *',
                        hintText: 'Masukkan label kolom input',
                        prefixIcon: Icon(Icons.label_outline_rounded),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: placeholderCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Placeholder / Petunjuk Pengisian',
                        hintText: 'Masukkan petunjuk pengisian placeholder',
                        prefixIcon: Icon(Icons.help_outline_rounded),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Wajib Diisi (Required)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: const Text('Pengguna tidak dapat menyimpan form jika kolom ini kosong', style: TextStyle(fontSize: 11)),
                      value: isRequired,
                      activeThumbColor: _selectedAccent,
                      onChanged: (val) => setD(() => isRequired = val),
                    ),

                    // Step 3: Jika Dropdown atau Select -> Opsi Pilihan
                    if (selectedType == InputFieldType.dropdown || selectedType == InputFieldType.select) ...[
                      const SizedBox(height: 14),
                      Text(
                        '3. DAFTAR PILIHAN / OPSI (${options.length})',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _selectedAccent, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: newOptionCtrl,
                              decoration: const InputDecoration(
                                hintText: 'Ketik opsi baru...',
                                isDense: true,
                                prefixIcon: Icon(Icons.add_circle_outline, size: 18),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () {
                              final text = newOptionCtrl.text.trim();
                              if (text.isNotEmpty && !options.contains(text)) {
                                setD(() {
                                  options.add(text);
                                  newOptionCtrl.clear();
                                });
                              }
                            },
                            child: const Text('Tambah'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (options.isEmpty)
                        Text(
                          '* Tambahkan minimal 1 opsi untuk dropdown/select',
                          style: TextStyle(fontSize: 11, color: Colors.orange.shade700, fontStyle: FontStyle.italic),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: options.map((opt) {
                            return Chip(
                              label: Text(opt, style: const TextStyle(fontSize: 12)),
                              deleteIcon: const Icon(Icons.close, size: 14),
                              onDeleted: () => setD(() => options.remove(opt)),
                              deleteIconColor: Colors.redAccent,
                            );
                          }).toList(),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(LocalizationService.tr('btn_cancel')),
              ),
              ElevatedButton(
                onPressed: () {
                  final label = labelCtrl.text.trim();
                  if (label.isEmpty) return;

                  final newField = AppCustomInputField(
                    id: existing?.id ?? const Uuid().v4(),
                    label: label,
                    type: selectedType,
                    placeholder: placeholderCtrl.text.trim(),
                    isRequired: isRequired,
                    options: options,
                  );

                  setState(() {
                    final list = _customFieldsMap[_selectedConfigModule] ?? [];
                    if (existing == null) {
                      list.add(newField);
                    } else {
                      final idx = list.indexWhere((f) => f.id == existing.id);
                      if (idx >= 0) {
                        list[idx] = newField;
                      } else {
                        list.add(newField);
                      }
                    }
                    _customFieldsMap[_selectedConfigModule] = list;
                  });

                  AppSettingsService.customFieldsNotifier.value = Map.from(_customFieldsMap);
                  AppSettingsService.saveAdminConfigs(customFields: _customFieldsMap);

                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Kolom "$label" berhasil disimpan!'),
                      backgroundColor: Colors.green,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(LocalizationService.tr('btn_save'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _typeChoiceChip({
    required IconData icon,
    required String label,
    required InputFieldType type,
    required InputFieldType selectedType,
    required Function(InputFieldType) onSelect,
    required bool isDark,
  }) {
    final isSelected = type == selectedType;
    return InkWell(
      onTap: () => onSelect(type),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _selectedAccent.withAlpha(isDark ? 60 : 40) : (isDark ? const Color(0xFF141D2E) : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? _selectedAccent : (isDark ? const Color(0xFF243452) : Colors.grey.shade300),
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: isSelected ? _selectedAccent : (isDark ? Colors.white70 : Colors.black54)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? _selectedAccent : (isDark ? Colors.white : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandingTab(ThemeData theme, bool isDark, Color primary) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF131A26) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _selectedAccent, width: 1.5),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _selectedAccent,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: _selectedAccent.withAlpha(120), blurRadius: 10, offset: const Offset(0, 4))],
                  ),
                  child: Center(
                    child: AppSettingsService.buildLogoWidget(width: 36, height: 36, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _appNameCtrl.text.isEmpty ? 'OSIS Management' : _appNameCtrl.text,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _appSubtitleCtrl.text.isEmpty ? 'Sistem Manajemen Digital' : _appSubtitleCtrl.text,
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionHeader(title: LocalizationService.tr('theme_color_wheel'), icon: Icons.color_lens_rounded, color: _selectedAccent),
          const SizedBox(height: 12),
          ColorWheelPicker(initialColor: _selectedAccent, onColorChanged: _onColorChanged),
          const SizedBox(height: 20),
          _sectionHeader(title: LocalizationService.tr('color_presets'), icon: Icons.palette_rounded, color: _selectedAccent),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: theme.cardTheme.color, borderRadius: BorderRadius.circular(16), border: Border.all(color: isDark ? const Color(0xFF243452) : const Color(0xFFE2E8F0))),
            child: Wrap(
              spacing: 10, runSpacing: 10,
              children: AppSettingsService.presets.map((p) {
                final isSel = _selectedAccent.toARGB32() == p.color.toARGB32();
                return InkWell(
                  onTap: () => _onColorChanged(p.color),
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSel ? p.color.withAlpha(45) : Colors.transparent,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: isSel ? p.color : (isDark ? Colors.white24 : Colors.grey.shade300), width: isSel ? 2 : 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.color, p.darkColor]))),
                        const SizedBox(width: 8),
                        Text(p.name, style: TextStyle(fontSize: 12, fontWeight: isSel ? FontWeight.bold : FontWeight.w500)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 24),
          _sectionHeader(title: LocalizationService.tr('app_identity'), icon: Icons.badge_outlined, color: _selectedAccent),
          const SizedBox(height: 12),
          TextField(controller: _appNameCtrl, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: LocalizationService.tr('app_name_label'), prefixIcon: const Icon(Icons.title_rounded))),
          const SizedBox(height: 12),
          TextField(controller: _appSubtitleCtrl, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: LocalizationService.tr('app_subtitle_label'), prefixIcon: const Icon(Icons.subtitles_outlined))),
          const SizedBox(height: 16),

          // Logo Uploader Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.cardTheme.color,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF243452) : const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.image_outlined, size: 20, color: Colors.blueAccent),
                    const SizedBox(width: 8),
                    Text(
                      'Logo Aplikasi (Pilih File Gambar)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                      ),
                      child: Center(
                        child: AppSettingsService.buildLogoWidget(width: 56, height: 56, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _pickLogoFile,
                            icon: const Icon(Icons.file_upload_outlined, size: 18),
                            label: const Text('Pilih File Logo (Gambar)'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                          if (_logoUrlCtrl.text.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _clearLogo,
                              icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                              label: const Text('Gunakan Logo Bawaan', style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.redAccent),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKonfigurasiInputTab(ThemeData theme, bool isDark, Color primary) {
    final modules = [
      {'id': 'laporan', 'title': 'Laporan Kegiatan', 'icon': Icons.article_outlined},
      {'id': 'proker', 'title': 'Program Kerja', 'icon': Icons.assignment_outlined},
      {'id': 'pelanggaran', 'title': 'Catat Pelanggaran', 'icon': Icons.warning_amber_rounded},
      {'id': 'rekap', 'title': 'Rekap Disiplin', 'icon': Icons.bar_chart_rounded},
      {'id': 'arsip', 'title': 'Arsip Berkas', 'icon': Icons.folder_outlined},
      {'id': 'kebaikan', 'title': 'Catat Kebaikan', 'icon': Icons.volunteer_activism_rounded},
      {'id': 'agenda', 'title': 'Agenda Kegiatan', 'icon': Icons.event_note_rounded},
      {'id': 'inventaris', 'title': 'Inventaris Barang', 'icon': Icons.inventory_2_outlined},
      {'id': 'pengumuman', 'title': 'Pengumuman', 'icon': Icons.campaign_outlined},
      {'id': 'dokumentasi', 'title': 'Dokumentasi', 'icon': Icons.photo_library_outlined},
      {'id': 'kas', 'title': 'Kas & Keuangan', 'icon': Icons.account_balance_wallet_outlined},
      {'id': 'pengurus', 'title': 'Data Pengurus', 'icon': Icons.people_alt_outlined},
    ];

    final currentFields = _customFieldsMap[_selectedConfigModule] ?? [];

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner Penjelasan
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141D2E) : Colors.blue.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isDark ? const Color(0xFF243452) : Colors.blue.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.tune_rounded, color: isDark ? const Color(0xFF38BDF8) : Colors.blue.shade700, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Form Builder & Konfigurasi Kolom Input (Admin)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.blue.shade900),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pilih tipe input (Teks, Dropdown, Select, Tanggal, File, Angka), atur placeholder, opsi, dan validasi untuk setiap modul.',
                        style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.blue.shade800),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Module Selector Tabs / Chips
          Text(
            'PILIH MODUL / HALAMAN YANG DIKONFIGURASI:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _selectedAccent, letterSpacing: 0.8),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: modules.map((m) {
                final isSel = _selectedConfigModule == m['id'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(m['icon'] as IconData, size: 16, color: isSel ? Colors.white : (isDark ? Colors.white70 : Colors.black87)),
                    label: Text(m['title'] as String),
                    selected: isSel,
                    selectedColor: _selectedAccent,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      color: isSel ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                    ),
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _selectedConfigModule = m['id'] as String);
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),

          // Header List Kolom
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DAFTAR KOLOM INPUT (${currentFields.length})',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white70 : Colors.black87,
                        letterSpacing: 0.6),
                  ),
                  if (currentFields.length > 1) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Tahan & geser baris untuk mengatur urutan input',
                      style: TextStyle(
                          fontSize: 10,
                          color: _selectedAccent,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ],
              ),
              ElevatedButton.icon(
                onPressed: () => _showAddOrEditCustomFieldDialog(),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                label: const Text('Tambah Input',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Daftar Kolom Form Cards (Drag & Drop Reorderable)
          if (currentFields.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141D2E) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: isDark
                        ? const Color(0xFF243452)
                        : Colors.grey.shade200),
              ),
              child: const Center(
                child: Column(
                  children: [
                    Icon(Icons.format_list_bulleted_add,
                        size: 40, color: Colors.grey),
                    SizedBox(height: 8),
                    Text(
                        'Belum ada kolom input khusus. Klik "Tambah Input" untuk menambahkan.'),
                  ],
                ),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: currentFields.length,
              buildDefaultDragHandles: false,
              onReorderItem: (int oldIndex, int newIndex) {
                setState(() {
                  final item = currentFields.removeAt(oldIndex);
                  currentFields.insert(newIndex, item);
                  _customFieldsMap[_selectedConfigModule] = currentFields;
                });
                AppSettingsService.customFieldsNotifier.value =
                    Map.from(_customFieldsMap);
                AppSettingsService.saveAdminConfigs(
                    customFields: _customFieldsMap);

                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(Icons.swap_vert_rounded,
                            color: Colors.white, size: 18),
                        const SizedBox(width: 8),
                        Text(
                            'Susunan input berhasil diubah & disimpan otomatis!'),
                      ],
                    ),
                    backgroundColor: _selectedAccent,
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
              itemBuilder: (ctx, idx) {
                final f = currentFields[idx];

                IconData typeIcon = Icons.text_fields_rounded;
                String typeName = 'Teks';
                Color typeColor = Colors.blue;

                switch (f.type) {
                  case InputFieldType.text:
                    typeIcon = Icons.text_fields_rounded;
                    typeName = 'Teks';
                    typeColor = Colors.blue;
                    break;
                  case InputFieldType.dropdown:
                    typeIcon = Icons.arrow_drop_down_circle_outlined;
                    typeName = 'Dropdown';
                    typeColor = Colors.purple;
                    break;
                  case InputFieldType.select:
                    typeIcon = Icons.check_circle_outline_rounded;
                    typeName = 'Select';
                    typeColor = Colors.teal;
                    break;
                  case InputFieldType.date:
                    typeIcon = Icons.calendar_today_rounded;
                    typeName = 'Tanggal';
                    typeColor = Colors.amber.shade700;
                    break;
                  case InputFieldType.file:
                    typeIcon = Icons.attach_file_rounded;
                    typeName = 'File';
                    typeColor = Colors.indigo;
                    break;
                  case InputFieldType.number:
                    typeIcon = Icons.pin_outlined;
                    typeName = 'Angka';
                    typeColor = Colors.orange;
                    break;
                }

                return Container(
                  key: ValueKey(f.id),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF141D2E) : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: isDark
                            ? const Color(0xFF243452)
                            : const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 30 : 10),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          // Drag Handle
                          ReorderableDragStartListener(
                            index: idx,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                              decoration: BoxDecoration(
                                color: (isDark
                                        ? Colors.white
                                        : Colors.grey.shade700)
                                    .withAlpha(20),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.drag_indicator_rounded,
                                      size: 18,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.grey.shade700),
                                  const SizedBox(width: 2),
                                  Text(
                                    '#${idx + 1}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.grey.shade700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Type Badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: typeColor.withAlpha(isDark ? 50 : 30),
                              borderRadius: BorderRadius.circular(8),
                              border:
                                  Border.all(color: typeColor.withAlpha(100)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(typeIcon, size: 13, color: typeColor),
                                const SizedBox(width: 4),
                                Text(typeName,
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: typeColor)),
                              ],
                            ),
                          ),
                          if (f.isRequired) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red.withAlpha(isDark ? 40 : 25),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('Wajib',
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.redAccent)),
                            ),
                          ],
                          const Spacer(),

                          // Panah Naik / Turun
                          if (idx > 0)
                            IconButton(
                              icon: const Icon(Icons.arrow_upward_rounded,
                                  size: 16),
                              tooltip: 'Pindahkan ke atas',
                              onPressed: () {
                                setState(() {
                                  final item = currentFields.removeAt(idx);
                                  currentFields.insert(idx - 1, item);
                                  _customFieldsMap[_selectedConfigModule] =
                                      currentFields;
                                });
                                AppSettingsService.customFieldsNotifier.value =
                                    Map.from(_customFieldsMap);
                                AppSettingsService.saveAdminConfigs(
                                    customFields: _customFieldsMap);
                              },
                              constraints: const BoxConstraints(),
                              padding: const EdgeInsets.all(4),
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          if (idx < currentFields.length - 1)
                            IconButton(
                              icon: const Icon(Icons.arrow_downward_rounded,
                                  size: 16),
                              tooltip: 'Pindahkan ke bawah',
                              onPressed: () {
                                setState(() {
                                  final item = currentFields.removeAt(idx);
                                  currentFields.insert(idx + 1, item);
                                  _customFieldsMap[_selectedConfigModule] =
                                      currentFields;
                                });
                                AppSettingsService.customFieldsNotifier.value =
                                    Map.from(_customFieldsMap);
                                AppSettingsService.saveAdminConfigs(
                                    customFields: _customFieldsMap);
                              },
                              constraints: const BoxConstraints(),
                              padding: const EdgeInsets.all(4),
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),

                          // Edit Button
                          IconButton(
                            icon: const Icon(Icons.edit_outlined,
                                size: 18, color: Colors.blueAccent),
                            tooltip: 'Edit Kolom',
                            onPressed: () =>
                                _showAddOrEditCustomFieldDialog(existing: f),
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.all(6),
                          ),
                          const SizedBox(width: 4),

                          // Delete Button
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: Colors.redAccent),
                            tooltip: 'Hapus Kolom',
                            onPressed: () {
                              setState(() {
                                currentFields.removeAt(idx);
                                _customFieldsMap[_selectedConfigModule] =
                                    currentFields;
                              });
                              AppSettingsService.customFieldsNotifier.value =
                                  Map.from(_customFieldsMap);
                              AppSettingsService.saveAdminConfigs(
                                  customFields: _customFieldsMap);
                            },
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.all(6),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        f.label,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87),
                      ),
                      if (f.placeholder.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Placeholder: "${f.placeholder}"',
                          style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                              fontStyle: FontStyle.italic),
                        ),
                      ],
                      if (f.options.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: f.options.map((opt) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0E1626)
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF243452)
                                        : Colors.grey.shade300),
                              ),
                              child: Text(opt,
                                  style: const TextStyle(fontSize: 11)),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildTataTertibTab(ThemeData theme, bool isDark, Color primary) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(title: 'Batas Poin Surat Peringatan & Sanksi', icon: Icons.rule_rounded, color: _selectedAccent),
          const SizedBox(height: 12),
          TextField(
            controller: _sp1Ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Batas Poin SP 1 (Surat Peringatan 1)',
              prefixIcon: Icon(Icons.warning_amber_rounded, color: Colors.amber),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _sp2Ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Batas Poin SP 2 (Surat Peringatan 2)',
              prefixIcon: Icon(Icons.report_problem_outlined, color: Colors.orange),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _sp3Ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Batas Poin SP 3 (Panggilan Orang Tua)',
              prefixIcon: Icon(Icons.error_outline_rounded, color: Colors.deepOrange),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _skorsingCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Batas Poin Tindakan Skorsing / Sidang',
              prefixIcon: Icon(Icons.gavel_rounded, color: Colors.red),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionHeader(title: 'Kolom Input Catat Pelanggaran (${_pelanggaranFields.length})', icon: Icons.playlist_add_check_rounded, color: _selectedAccent),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.green),
                onPressed: () => _showAddChipDialog('Kolom Input Pelanggaran', (val) => setState(() => _pelanggaranFields.add(val))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _pelanggaranFields.map((pf) => Chip(
              label: Text(pf, style: const TextStyle(fontSize: 12)),
              onDeleted: () => setState(() => _pelanggaranFields.remove(pf)),
              deleteIconColor: Colors.redAccent,
            )).toList(),
          ),
        ],
      ),
    );
  }

  void _showAddOrEditSekbidDialog({SekbidItem? existing}) {
    final idCtrl = TextEditingController(text: existing?.id ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final deskCtrl = TextEditingController(text: existing?.deskripsi ?? '');
    final urutanCtrl = TextEditingController(text: existing != null ? existing.urutan.toString() : '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(existing == null ? Icons.add_circle_outline_rounded : Icons.edit_note_rounded, color: _selectedAccent),
            const SizedBox(width: 8),
            Text(existing == null ? 'Tambah Sekbid Baru' : 'Edit Sekbid ${existing.id}'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (existing == null)
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ID / Kode Sekbid',
                    hintText: 'Masukkan ID atau kode sekbid',
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                )
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.key_rounded, color: Colors.grey),
                  title: const Text('ID Sekbid', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  subtitle: Text(existing.id, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Sekbid / Divisi',
                  hintText: 'Masukkan nama sekbid atau divisi',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: deskCtrl,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi / Bidang Tugas',
                  hintText: 'Masukkan deskripsi tugas atau sekbid',
                  prefixIcon: Icon(Icons.description_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urutanCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Nomor Urutan',
                  hintText: 'Masukkan nomor urutan (bawaan: ${_sekbidItems.length + 1})',
                  prefixIcon: const Icon(Icons.format_list_numbered_rounded),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(LocalizationService.tr('btn_cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              final id = existing?.id ?? idCtrl.text.trim().toUpperCase();
              final name = nameCtrl.text.trim();
              final desk = deskCtrl.text.trim();
              final urutan = int.tryParse(urutanCtrl.text.trim()) ?? (_sekbidItems.length + 1);

              if (id.isEmpty || name.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('ID dan Nama Sekbid tidak boleh kosong'), backgroundColor: Colors.orange),
                );
                return;
              }

              final item = SekbidItem(
                id: id,
                name: name,
                deskripsi: desk,
                urutan: urutan,
              );

              Navigator.pop(ctx);
              await DataService.saveSekbidItem(item);
              await _loadSekbidItems();

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Sekbid "$name" berhasil disimpan!'), backgroundColor: Colors.green),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: _selectedAccent, foregroundColor: Colors.white),
            child: Text(LocalizationService.tr('btn_save')),
          ),
        ],
      ),
    );
  }

  void _showDeleteSekbidDialog(SekbidItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Hapus Sekbid?'),
          ],
        ),
        content: Text('Apakah Anda yakin ingin menghapus Sekbid "${item.name}" (${item.id})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(LocalizationService.tr('btn_cancel')),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: Text(LocalizationService.tr('btn_delete')),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await DataService.deleteSekbidItem(item.id);
              await _loadSekbidItems();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Sekbid "${item.name}" berhasil dihapus'), backgroundColor: Colors.red),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildProkerLaporanTab(ThemeData theme, bool isDark, Color primary) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── TABEL SEKBID / DIVISI OSIS ─────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionHeader(title: 'Tabel Sekbid / Divisi OSIS (${_sekbidItems.length})', icon: Icons.table_chart_rounded, color: _selectedAccent),
              ElevatedButton.icon(
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Tambah Sekbid', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _selectedAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _showAddOrEditSekbidDialog(),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Container Tabel Sekbid
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141D2E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF243452) : const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isDark ? 30 : 10),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: _loadingSekbid
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _sekbidItems.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('Belum ada data di tabel sekbid.')),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              isDark ? const Color(0xFF1A2639) : const Color(0xFFF1F5F9),
                            ),
                            columnSpacing: 20,
                            horizontalMargin: 16,
                            columns: const [
                              DataColumn(label: Text('No', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('ID Sekbid', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Nama Sekbid', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Bidang / Deskripsi', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Aksi', style: TextStyle(fontWeight: FontWeight.bold))),
                            ],
                            rows: _sekbidItems.map((s) {
                              return DataRow(
                                cells: [
                                  DataCell(
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _selectedAccent.withAlpha(isDark ? 40 : 25),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text('${s.urutan}', style: TextStyle(fontWeight: FontWeight.bold, color: _selectedAccent)),
                                    ),
                                  ),
                                  DataCell(
                                    Text(s.id, style: const TextStyle(fontWeight: FontWeight.bold)),
                                  ),
                                  DataCell(
                                    Text(s.name),
                                  ),
                                  DataCell(
                                    Text(
                                      s.deskripsi.isNotEmpty ? s.deskripsi : AuthService.getDisplayName(s.id),
                                      style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
                                    ),
                                  ),
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined, size: 18, color: Colors.blueAccent),
                                          tooltip: 'Edit Sekbid',
                                          onPressed: () => _showAddOrEditSekbidDialog(existing: s),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                                          tooltip: 'Hapus Sekbid',
                                          onPressed: () => _showDeleteSekbidDialog(s),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionHeader(title: 'Kategori Laporan Kegiatan (${_laporanCategories.length})', icon: Icons.category_rounded, color: _selectedAccent),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.green),
                onPressed: () => _showAddChipDialog('Kategori Laporan Baru', (val) => setState(() => _laporanCategories.add(val))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _laporanCategories.map((c) => Chip(
              label: Text(c, style: const TextStyle(fontSize: 12)),
              onDeleted: () => setState(() => _laporanCategories.remove(c)),
              deleteIconColor: Colors.redAccent,
            )).toList(),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionHeader(title: 'Kolom Input & Format Laporan (${_laporanFields.length})', icon: Icons.view_list_rounded, color: _selectedAccent),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.green),
                onPressed: () => _showAddChipDialog('Kolom Laporan Baru', (val) => setState(() => _laporanFields.add(val))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _laporanFields.map((lf) => Chip(
              label: Text(lf, style: const TextStyle(fontSize: 12)),
              onDeleted: () => setState(() => _laporanFields.remove(lf)),
              deleteIconColor: Colors.redAccent,
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildArsipTab(ThemeData theme, bool isDark, Color primary) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(title: 'Batas Ukuran Berkas', icon: Icons.upload_file_rounded, color: _selectedAccent),
          const SizedBox(height: 12),
          TextField(
            controller: _arsipMaxMbCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Maksimal Ukuran Upload per Berkas (MB)',
              prefixIcon: Icon(Icons.sd_storage_rounded),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionHeader(title: 'Folder Kategori Arsip (${_arsipFolders.length})', icon: Icons.folder_copy_rounded, color: _selectedAccent),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.green),
                onPressed: () => _showAddChipDialog('Folder Arsip Baru', (val) => setState(() => _arsipFolders.add(val))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _arsipFolders.map((f) => Chip(
              label: Text(f, style: const TextStyle(fontSize: 12)),
              onDeleted: () => setState(() => _arsipFolders.remove(f)),
              deleteIconColor: Colors.redAccent,
            )).toList(),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _sectionHeader(title: 'Ekstensi File Diizinkan (${_arsipAllowedExts.length})', icon: Icons.extension_rounded, color: _selectedAccent),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.green),
                onPressed: () => _showAddChipDialog('Ekstensi File Baru', (val) => setState(() => _arsipAllowedExts.add(val.replaceAll('.', '').toLowerCase()))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: _arsipAllowedExts.map((ext) => Chip(
              label: Text('.$ext', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              onDeleted: () => setState(() => _arsipAllowedExts.remove(ext)),
              deleteIconColor: Colors.redAccent,
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildKasConfigTab(ThemeData theme, bool isDark, Color primary) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banner Info
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF131B2A) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF223048) : const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: primary.withAlpha(isDark ? 50 : 25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.account_balance_wallet_rounded, color: primary, size: 24),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Konfigurasi Kas & Iuran OSIS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      SizedBox(height: 2),
                      Text(
                        'Atur nominal iuran standar, target saldo organisasi, dan aturan kas.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 1. Iuran Kas Wajib Bawaan
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF131B2A) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF223048) : const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.payments_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Iuran Kas Wajib Standar per Pertemuan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Nominal ini akan otomatis terpasang saat Bendahara membuat sesi pencatatan kas baru.',
                  style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _kasIuranCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    prefixText: 'Rp ',
                    isDense: true,
                    border: OutlineInputBorder(),
                    hintText: '5000',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. Target Saldo Kas Organisasi
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF131B2A) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF223048) : const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.savings_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Target Saldo Kas Operasional', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Batas target saldo kas organisasi untuk kebutuhan kegiatan sekolah.',
                  style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _kasTargetSaldoCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    prefixText: 'Rp ',
                    isDense: true,
                    border: OutlineInputBorder(),
                    hintText: '1000000',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. Aturan & SOP Kas OSIS
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF131B2A) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isDark ? const Color(0xFF223048) : const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.rule_folder_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Aturan & SOP Pembayaran Kas OSIS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Pedoman tata tertib kas yang berlaku bagi seluruh pengurus OSIS.',
                  style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _kasAturanCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    hintText: 'Tuliskan aturan kas OSIS...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Tombol Simpan Kas
          ElevatedButton.icon(
            onPressed: _saving ? null : _saveAllConfigs,
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text('Simpan', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildAccountsTab(ThemeData theme, bool isDark, Color primary) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(child: Text('Daftar Akun (${_accounts.length})', style: const TextStyle(fontWeight: FontWeight.bold))),
              IconButton(icon: const Icon(Icons.sync_rounded), onPressed: _isSyncing ? null : _syncAccountsCloud),
              ElevatedButton.icon(onPressed: () => _showAddOrEditAccountDialog(), icon: const Icon(Icons.person_add_rounded, size: 16), label: const Text('Tambah')),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: _accounts.length,
            itemBuilder: (_, i) {
              final acc = _accounts[i];
              return ListTile(
                title: Text(acc.username, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${acc.displayName} • ${acc.role}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _showAddOrEditAccountDialog(acc)),
                    if (acc.username != 'ADMIN') IconButton(icon: const Icon(Icons.delete_outline_rounded, color: Colors.red), onPressed: () => _showDeleteAccountDialog(acc)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader({required String title, required IconData icon, required Color color}) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Text(title.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0, color: color)),
      ],
    );
  }
}
