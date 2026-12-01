import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'data_service.dart';
import 'sync_service.dart';
import 'app_settings_service.dart';

class AppAccount {
  final String username;
  final String password;
  final String role;
  final String displayName;

  const AppAccount({
    required this.username,
    required this.password,
    required this.role,
    required this.displayName,
  });

  Map<String, dynamic> toJson() => {
    'username': username,
    'password': password,
    'role': role,
    'display_name': displayName,
  };

  factory AppAccount.fromJson(Map<String, dynamic> json) => AppAccount(
    username: json['username']?.toString() ?? '',
    password: json['password']?.toString() ?? '',
    role: json['role']?.toString() ?? 'SEKBID',
    displayName: json['display_name']?.toString() ?? json['username']?.toString() ?? '',
  );
}

class AuthService {
  static const _keyLoggedIn    = 'logged_in';
  static const _keyUserName    = 'user_name';
  static const _keyDisplayName = 'user_display_name';
  static const _keyUserRole    = 'user_role';
  static const _keyAccounts    = 'accounts_v6'; // salted hash cache
  static const _keyFailedPrefix = 'auth_failed_';
  static const _keyLockoutPrefix = 'auth_lockout_';
  static const int _maxFailedAttempts = 5;

  /// Menghasilkan hash SHA-256 dengan salt acak kriptografis (`sha256$<salt>$<hex>`).
  static String hashPassword(String password, [String? salt]) {
    final s = salt ?? _generateSalt();
    final digest = sha256.convert(utf8.encode('$s:$password')).toString();
    return 'sha256\$$s\$$digest';
  }

  static String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  /// Perbandingan string konstan-waktu untuk mencegah timing attack.
  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Verifikasi password terhadap format hash `sha256$salt$hex` maupun legacy plaintext.
  static bool verifyPassword(String input, String stored) {
    if (stored.startsWith('sha256\$')) {
      final parts = stored.split('\$');
      if (parts.length != 3) return false;
      final expected = hashPassword(input, parts[1]);
      return _constantTimeEquals(expected, stored);
    }
    return _constantTimeEquals(input, stored);
  }

  /// Sisa waktu kunci (detik) akibat percobaan login gagal berulang.
  static Future<int> getLockoutRemainingSeconds(String username) async {
    final uname = normalizeUsername(username);
    if (uname.isEmpty) return 0;
    final p = await _sp;
    final untilMs = p.getInt('$_keyLockoutPrefix$uname') ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (untilMs <= nowMs) return 0;
    return ((untilMs - nowMs) / 1000).ceil();
  }

  static Future<void> _recordFailedAttempt(String uname) async {
    final p = await _sp;
    final count = (p.getInt('$_keyFailedPrefix$uname') ?? 0) + 1;
    await p.setInt('$_keyFailedPrefix$uname', count);
    if (count >= _maxFailedAttempts) {
      final multiplier = (count - _maxFailedAttempts) + 1;
      final lockSeconds = (30 * multiplier).clamp(30, 300);
      final untilMs = DateTime.now().millisecondsSinceEpoch + lockSeconds * 1000;
      await p.setInt('$_keyLockoutPrefix$uname', untilMs);
    }
  }

  static Future<void> _clearFailedAttempts(String uname) async {
    final p = await _sp;
    await p.remove('$_keyFailedPrefix$uname');
    await p.remove('$_keyLockoutPrefix$uname');
  }

  static SharedPreferences? _prefs;
  static Future<SharedPreferences> get _sp async =>
      _prefs ??= await SharedPreferences.getInstance();

  static const Map<String, String> _defaults = {
    'ADMIN'      : 'EndyMahavira24!!@',
    'KEPSEK'     : 'KepalaSekolahBaknus',
    'PEMBINA'    : 'PembinaOSIS',
    'KESISWAAN'  : 'KesiswaanBaknus',
    'KETUA'      : 'OSISBN666',
    'WAKIL'      : 'OSISBN666',
    'SEKRETARIS' : 'OSISBN666',
    'BENDAHARA'  : 'OSISBN666',
    'SEKBID1'    : 'KeimananTakwa',
    'SEKBID2'    : 'BudiPekerti',
    'SEKBID3'    : 'Bela Negara',
    'SEKBID4'    : 'PrestasiAkademik',
    'SEKBID5'    : 'Demokrasi',
    'SEKBID6'    : 'Kewirausahaan',
    'SEKBID7'    : 'KebugaranJasmani',
    'SEKBID8'    : 'SastraBudaya',
    'SEKBID9'    : 'TeknologiInformasi',
    'SEKBID10'   : 'KomunikasiBahasa',
    'USER'       : 'SMK-Baknus666',
    'VIEWER'     : 'SMK-Baknus666',
  };

  static const Map<String, String> defaultDisplayNames = {
    'ADMIN'      : 'Admin Aplikasi OSIS Management',
    'KEPSEK'     : 'Kepala Sekolah (Principal)',
    'PEMBINA'    : 'Pembina OSIS',
    'KESISWAAN'  : 'Staf Kesiswaan',
    'KETUA'      : 'Ketua OSIS',
    'WAKIL'      : 'Wakil Ketua OSIS',
    'SEKRETARIS' : 'Sekretaris OSIS',
    'BENDAHARA'  : 'Bendahara OSIS',
    'SEKBID1'    : 'Sekbid 1 (Keimanan & Ketakwaan)',
    'SEKBID2'    : 'Sekbid 2 (Budi Pekerti)',
    'SEKBID3'    : 'Sekbid 3 (Bela Negara)',
    'SEKBID4'    : 'Sekbid 4 (Prestasi Akademik)',
    'SEKBID5'    : 'Sekbid 5 (Demokrasi)',
    'SEKBID6'    : 'Sekbid 6 (Kewirausahaan)',
    'SEKBID7'    : 'Sekbid 7 (Kebugaran Jasmani)',
    'SEKBID8'    : 'Sekbid 8 (Sastra & Budaya)',
    'SEKBID9'    : 'Teknologi Informasi',
    'SEKBID10'   : 'Sekbid 10 (Komunikasi & Bahasa)',
    'USER'       : 'Viewer',
    'VIEWER'     : 'Viewer',
  };


  static const Map<String, String> defaultRoles = {
    'ADMIN'      : 'ADMIN',
    'KEPSEK'     : 'KEPALA_SEKOLAH',
    'PEMBINA'    : 'PEMBINA',
    'KESISWAAN'  : 'KESISWAAN',
    'KETUA'      : 'KETUA',
    'WAKIL'      : 'WAKIL',
    'SEKRETARIS' : 'SEKRETARIS',
    'BENDAHARA'  : 'BENDAHARA',
    'SEKBID1'    : 'SEKBID',
    'SEKBID2'    : 'SEKBID',
    'SEKBID3'    : 'SEKBID',
    'SEKBID4'    : 'SEKBID',
    'SEKBID5'    : 'SEKBID',
    'SEKBID6'    : 'SEKBID',
    'SEKBID7'    : 'SEKBID',
    'SEKBID8'    : 'SEKBID',
    'SEKBID9'    : 'SEKBID',
    'SEKBID10'   : 'SEKBID',
    'USER'       : 'VIEWER',
    'VIEWER'     : 'VIEWER',
  };

  static Map<String, AppAccount>? _accountDetails;

  static SupabaseClient? get _supabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Normalisasi username: trim spasi, hilangkan spasi ganda, dan ubah ke UPPERCASE.
  static String normalizeUsername(String input) {
    String clean = input.trim().toUpperCase();
    clean = clean.replaceAll(RegExp(r'\s+'), '');
    return clean;
  }

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await _loadAccountsFromCache();
    // Non-blocking sync with Supabase
    syncWithSupabase();
  }

  static Future<Map<String, String>> _loadAccountsFromCache() async {
    final prefs = await _sp;
    final raw = prefs.getStringList(_keyAccounts);
    _accountDetails = {};

    if (raw == null) {
      for (final e in _defaults.entries) {
        _accountDetails![e.key] = AppAccount(
          username: e.key,
          password: e.value,
          role: defaultRoles[e.key] ?? (e.key.startsWith('SEKBID') ? 'SEKBID' : e.key),
          displayName: defaultDisplayNames[e.key] ?? e.key,
        );
      }
      await _saveAccountsToCache();
      return _defaults;
    }

    final map = <String, String>{};
    for (final entry in raw) {
      // Format: username:::password:::role:::displayName
      final parts = entry.split(':::');
      if (parts.isNotEmpty) {
        final u = parts[0].toUpperCase();
        final p = parts.length > 1 ? parts[1] : (_defaults[u] ?? '');
        final r = parts.length > 2 ? parts[2] : (defaultRoles[u] ?? (u.startsWith('SEKBID') ? 'SEKBID' : u));
        final d = parts.length > 3 ? parts[3] : (defaultDisplayNames[u] ?? u);

        map[u] = p;
        _accountDetails![u] = AppAccount(username: u, password: p, role: r, displayName: d);
      }
    }

    // Pastikan semua default accounts ada
    bool changed = false;
    for (final e in _defaults.entries) {
      if (!_accountDetails!.containsKey(e.key)) {
        _accountDetails![e.key] = AppAccount(
          username: e.key,
          password: e.value,
          role: defaultRoles[e.key] ?? (e.key.startsWith('SEKBID') ? 'SEKBID' : e.key),
          displayName: defaultDisplayNames[e.key] ?? e.key,
        );
        map[e.key] = e.value;
        changed = true;
      }
    }

    if (changed) {
      await _saveAccountsToCache();
    }
    return map;
  }

  static Future<void> _saveAccountsToCache() async {
    final prefs = await _sp;
    final list = <String>[];
    for (final acc in (_accountDetails ?? {}).values) {
      final safePass = acc.password.startsWith('sha256\$') ? acc.password : hashPassword(acc.password);
      list.add('${acc.username}:::$safePass:::${acc.role}:::${acc.displayName}');
    }
    await prefs.setStringList(_keyAccounts, list);
  }

  /// Sinkronisasi akun dengan Supabase Cloud.
  static Future<bool> syncWithSupabase() async {
    try {
      final client = _supabase;
      if (client == null) return false;

      final rows = await client.from('accounts').select('username, password, role, display_name');
      if (rows.isEmpty) {
        debugPrint('Tabel accounts di Supabase kosong, melakukan initial seed default...');
        final seedData = _defaults.entries.map((e) => {
          'username': e.key,
          'password': e.value,
          'role': defaultRoles[e.key] ?? (e.key.startsWith('SEKBID') ? 'SEKBID' : e.key),
          'display_name': defaultDisplayNames[e.key] ?? e.key,
        }).toList();

        await client.from('accounts').upsert(seedData, onConflict: 'username');
        await _loadAccountsFromCache();
        return true;
      }

      final remoteAccounts = <String, AppAccount>{};
      for (final r in rows) {
        final u = (r['username']?.toString() ?? '').trim().toUpperCase();
        final p = r['password']?.toString() ?? '';
        final role = r['role']?.toString() ?? (defaultRoles[u] ?? (u.startsWith('SEKBID') ? 'SEKBID' : u));
        final dName = (r['display_name']?.toString() ?? '').trim().isNotEmpty
            ? r['display_name'].toString().trim()
            : (defaultDisplayNames[u] ?? u);

        if (u.isNotEmpty) {
          remoteAccounts[u] = AppAccount(username: u, password: p, role: role, displayName: dName);
        }
      }

      // Pastikan ADMIN & default akun selalu tersedia
      for (final e in _defaults.entries) {
        if (!remoteAccounts.containsKey(e.key)) {
          remoteAccounts[e.key] = AppAccount(
            username: e.key,
            password: e.value,
            role: defaultRoles[e.key] ?? (e.key.startsWith('SEKBID') ? 'SEKBID' : e.key),
            displayName: defaultDisplayNames[e.key] ?? e.key,
          );
        }
      }

      _accountDetails = remoteAccounts;
      await _saveAccountsToCache();

      // Perbarui juga sesi lokal pengguna yang sedang login jika display_name berubah di Supabase
      final currentU = await getUserName();
      if (currentU != null && remoteAccounts.containsKey(currentU)) {
        final currentAcc = remoteAccounts[currentU]!;
        final p = await _sp;
        await p.setString(_keyDisplayName, currentAcc.displayName);
        await p.setString(_keyUserRole, currentAcc.role);
      }

      debugPrint('AuthService: Berhasil sinkron ${remoteAccounts.length} akun & display_name dari Supabase.');
      return true;
    } catch (e) {
      debugPrint('AuthService syncWithSupabase warning/error: $e');
      return false;
    }
  }

  static List<String> get sekbidList => AppSettingsService.sekbidListNotifier.value;

  static List<String> get prokerUnits {
    final list = <String>[
      'KETUA', 'WAKIL', 'SEKRETARIS', 'BENDAHARA',
    ];
    for (final s in AppSettingsService.sekbidListNotifier.value) {
      if (!list.contains(s)) {
        list.add(s);
      }
    }
    return list;
  }

  static Map<String, String> get accounts {
    final map = <String, String>{};
    for (final e in (_accountDetails ?? {}).entries) {
      map[e.key] = e.value.password;
    }
    return Map.unmodifiable(map.isEmpty ? _defaults : map);
  }

  static List<AppAccount> get allAccounts {
    return (_accountDetails ?? {}).values.toList();
  }

  static AppAccount? getAccount(String username) {
    final u = normalizeUsername(username);
    return _accountDetails?[u];
  }

  static String getDisplayName(String username) {
    final u = normalizeUsername(username);
    final acc = _accountDetails?[u];
    if (acc != null && acc.displayName.trim().isNotEmpty) {
      return acc.displayName;
    }
    if (defaultDisplayNames.containsKey(u)) {
      return defaultDisplayNames[u]!;
    }
    if (u == 'KETUA') return 'Ketua OSIS';
    if (u == 'WAKIL') return 'Wakil Ketua OSIS';
    if (u == 'SEKRETARIS') return 'Sekretaris OSIS';
    if (u == 'BENDAHARA') return 'Bendahara OSIS';
    if (u == 'USER' || u == 'VIEWER') return 'User (Hanya Melihat)';
    return username;
  }

  static String getRole(String username) {
    final u = normalizeUsername(username);
    final saved = _accountDetails?[u]?.role;
    if (saved != null && saved.isNotEmpty) return saved.toUpperCase();
    if (defaultRoles.containsKey(u)) return defaultRoles[u]!;
    return (u.startsWith('SEKBID') ? 'SEKBID' : u);
  }

  /// Cek apakah pengguna hanya memiliki hak akses LIHAT SAJA (Read-Only)
  static bool isReadOnly(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return r == 'VIEWER' || r == 'USER' || r == 'LIHAT_SAJA' || r == 'GUEST' || u == 'USER' || u == 'VIEWER';
  }

  /// Cek apakah pengguna adalah Super Admin
  static bool isAdmin(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u == 'ADMIN' || r == 'ADMIN';
  }

  /// Cek apakah pengguna adalah Kepala Sekolah (Tingkat Pimpinan Eksekutif Tertinggi)
  static bool isKepalaSekolah(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u == 'KEPSEK' ||
        r == 'KEPALA_SEKOLAH' ||
        r == 'KEPSEK' ||
        r == 'PRINCIPAL' ||
        r == 'HEADMASTER';
  }

  /// Cek apakah pengguna memiliki akses eksekutif tertinggi (Kepala Sekolah / Admin)
  static bool hasExecutiveAccess(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    return isAdmin(u) || isKepalaSekolah(u);
  }

  /// Cek apakah pengguna adalah Pembina / Kesiswaan / Kepala Sekolah
  static bool isPembinaOrKesiswaan(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return isAdmin(u) ||
        isKepalaSekolah(u) ||
        u == 'PEMBINA' ||
        u == 'KESISWAAN' ||
        r == 'PEMBINA' ||
        r == 'KESISWAAN';
  }

  /// Cek apakah pengguna berhak memberikan pengesahan / approval resmi (Kepala Sekolah, Pembina, Admin)
  static bool canApproveOfficial(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    return isAdmin(u) || isKepalaSekolah(u) || isPembinaOrKesiswaan(u);
  }

  /// Cek apakah pengguna adalah BPH / SuperStaff (Kepala Sekolah, Admin, Pembina, Kesiswaan, Ketua, Wakil, Sekre, Bendahara)
  static bool isSuperStaff(String username) {
    if (username.isEmpty) return false;
    if (isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    const superRoles = {'ADMIN', 'KEPALA_SEKOLAH', 'KEPSEK', 'PEMBINA', 'KESISWAAN', 'KETUA', 'WAKIL', 'SEKRETARIS', 'BENDAHARA'};
    return isKepalaSekolah(u) || isPembinaOrKesiswaan(u) || superRoles.contains(u) || superRoles.contains(r);
  }

  /// Cek apakah pengguna berhak mengedit / mencatat Kas OSIS & Absensi OSIS:
  /// Hanya 7 Inti / Pimpinan yang berhak mengedit:
  /// - Ketua OSIS
  /// - Wakil Ketua 1 & Wakil Ketua 2
  /// - Sekretaris (1 & 2)
  /// - Bendahara (1 & 2)
  /// - Admin
  /// - Kesiswaan
  /// - Pembina OSIS
  /// - Kepala Sekolah
  /// Selain user di atas, menu kas dan absensi hanya bisa dilihat saja (read-only).
  static bool canEditKasAndAbsensi(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();

    const allowed = {
      'KETUA',
      'KETUA_OSIS',
      'WAKIL',
      'WAKIL1',
      'WAKIL2',
      'WAKIL_1',
      'WAKIL_2',
      'WAKILKETUA',
      'WAKIL_KETUA',
      'WAKILKETUA1',
      'WAKILKETUA2',
      'WAKIL_KETUA_1',
      'WAKIL_KETUA_2',
      'SEKRETARIS',
      'SEKRETARIS1',
      'SEKRETARIS2',
      'SEKRETARIS_1',
      'SEKRETARIS_2',
      'BENDAHARA',
      'BENDAHARA1',
      'BENDAHARA2',
      'BENDAHARA_1',
      'BENDAHARA_2',
      'ADMIN',
      'KESISWAAN',
      'PEMBINA',
      'PEMBINA_OSIS',
      'KEPSEK',
      'KEPALA_SEKOLAH',
      'PRINCIPAL',
    };
    if (allowed.contains(u) || allowed.contains(r)) return true;
    if (u.startsWith('WAKIL') || r.startsWith('WAKIL')) return true;
    if (u.startsWith('SEKRETARIS') || r.startsWith('SEKRETARIS')) return true;
    if (u.startsWith('BENDAHARA') || r.startsWith('BENDAHARA')) return true;
    return false;
  }

  /// Menu kas dan absensi dapat dilihat oleh seluruh pengguna (view only),
  /// namun pengeditan dibatasi oleh canEditKasAndAbsensi.
  static bool canAccessKasAndAbsensi(String username) => true;

  // ── 11. HAK AKSES APLIKASI (RBAC) SESUAI TINGKATAN PENGGUNA ─────────────

  /// Cek apakah pengguna adalah Ketua OSIS
  static bool isKetua(String username) {
    if (username.isEmpty || isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u == 'KETUA' || r == 'KETUA' || r == 'KETUA_OSIS';
  }

  /// Cek apakah pengguna adalah Wakil Ketua OSIS
  static bool isWakil(String username) {
    if (username.isEmpty || isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u.startsWith('WAKIL') || r.startsWith('WAKIL');
  }

  /// Cek apakah pengguna adalah Sekretaris OSIS
  static bool isSekretaris(String username) {
    if (username.isEmpty || isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u.startsWith('SEKRETARIS') || r.startsWith('SEKRETARIS');
  }

  /// Cek apakah pengguna adalah Bendahara OSIS
  static bool isBendahara(String username) {
    if (username.isEmpty || isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u.startsWith('BENDAHARA') || r.startsWith('BENDAHARA');
  }

  /// Cek apakah pengguna adalah Pembina OSIS
  static bool isPembina(String username) {
    if (username.isEmpty || isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u == 'PEMBINA' || r == 'PEMBINA' || u == 'KESISWAAN' || r == 'KESISWAAN' || isKepalaSekolah(u) || isAdmin(u);
  }

  /// Cek apakah pengguna adalah Koordinator Bidang (Sekbid 1..10)
  static bool isKoordinatorBidang(String username) {
    if (username.isEmpty || isReadOnly(username)) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return u.startsWith('SEKBID') || r.startsWith('SEKBID') || r == 'KOORDINATOR_BIDANG';
  }

  /// Cek apakah pengguna adalah Anggota OSIS biasa
  static bool isAnggotaOsis(String username) {
    if (username.isEmpty) return false;
    final u = normalizeUsername(username);
    final r = getRole(u).toUpperCase();
    return r == 'ANGGOTA' || r == 'ANGGOTA_OSIS' || isReadOnly(u);
  }

  /// Hak Kelola Organisasi (Profil OSIS, Pengurus, AD/ART): Admin, Pembina, Ketua, Wakil
  static bool canManageOrganisasi(String username) {
    return isAdmin(username) || isPembina(username) || isKetua(username) || isWakil(username);
  }

  /// Hak Kelola Administrasi & Surat: Admin, Ketua, Wakil, Sekretaris
  static bool canManageAdministrasi(String username) {
    return isAdmin(username) || isKetua(username) || isWakil(username) || isSekretaris(username);
  }

  /// Hak Kelola Keuangan OSIS: Admin, Bendahara, Ketua, Pembina
  static bool canManageKeuangan(String username) {
    return isAdmin(username) || isBendahara(username) || isKetua(username) || isPembina(username);
  }

  /// Hak Kelola Program Kerja: Admin, Pembina, Ketua, Wakil, atau Koordinator Bidang terkait
  static bool canManageProker(String username, [String? targetSekbid]) {
    if (isAdmin(username) || isPembina(username) || isKetua(username) || isWakil(username)) return true;
    if (isKoordinatorBidang(username)) {
      if (targetSekbid == null) return true;
      final u = normalizeUsername(username);
      return targetSekbid.toUpperCase() == u;
    }
    return false;
  }

  /// Hak Menyetujui / Memantau Kegiatan: Pembina OSIS, Kepala Sekolah, Admin, Ketua OSIS
  static bool canApproveKegiatan(String username) {
    return isAdmin(username) || isKepalaSekolah(username) || isPembina(username) || isKetua(username);
  }

  /// Hak Kelola Inventaris OSIS: Admin, Ketua, Wakil, Sekretaris
  static bool canManageInventaris(String username) {
    return isAdmin(username) || isKetua(username) || isWakil(username) || isSekretaris(username);
  }

  /// Hak Buat / Kirim Pengumuman: Admin, Pembina, Ketua, Wakil, Sekretaris, Koordinator Bidang
  static bool canPostPengumuman(String username) {
    return isAdmin(username) || isPembina(username) || isKetua(username) || isWakil(username) || isSekretaris(username) || isKoordinatorBidang(username);
  }

  /// Hak Menilai Kinerja Pengurus: Pembina, Ketua, Wakil, Admin
  static bool canNilaiKinerja(String username) {
    return isAdmin(username) || isPembina(username) || isKetua(username) || isWakil(username);
  }

  /// Autentikasi user dengan rate limiting, verifikasi hash aman, dan fallback offline cache.
  static Future<bool> authenticate(String username, String password) async {
    final uname = normalizeUsername(username);
    final pwd = password.trim();

    if (uname.isEmpty || pwd.isEmpty) return false;
    if (await getLockoutRemainingSeconds(uname) > 0) return false;

    // 1. Cek di remote Supabase terlebih dahulu untuk kredensial dan display_name terbaru
    try {
      final client = _supabase;
      if (client != null) {
        final rows = await client
            .from('accounts')
            .select('username, password, role, display_name')
            .eq('username', uname)
            .limit(1);

        if (rows.isNotEmpty) {
          final remotePass = rows.first['password']?.toString() ?? '';
          if (verifyPassword(pwd, remotePass)) {
            final role = rows.first['role']?.toString() ?? uname;
            final rawDName = rows.first['display_name']?.toString() ?? '';
            final dName = rawDName.trim().isNotEmpty ? rawDName.trim() : (defaultDisplayNames[uname] ?? uname);

            _accountDetails ??= {};
            final safePass = remotePass.startsWith('sha256\$') ? remotePass : hashPassword(remotePass);
            _accountDetails![uname] = AppAccount(username: uname, password: safePass, role: role, displayName: dName);
            await _saveAccountsToCache();
            await _clearFailedAttempts(uname);
            await saveSession(uname, displayName: dName, role: role);
            return true;
          } else {
            await _recordFailedAttempt(uname);
            return false;
          }
        }
      }
    } catch (e) {
      debugPrint('AuthService online auth error (falling back to local cache): $e');
    }

    // 2. Fallback: Cek cache lokal / default
    if (_accountDetails == null || _accountDetails!.isEmpty) {
      await _loadAccountsFromCache();
    }
    final localAcc = _accountDetails?[uname];
    if (localAcc != null && verifyPassword(pwd, localAcc.password)) {
      await _clearFailedAttempts(uname);
      await saveSession(uname, displayName: localAcc.displayName, role: localAcc.role);
      return true;
    }

    final defaultPass = _defaults[uname];
    if (defaultPass != null && verifyPassword(pwd, defaultPass)) {
      final dName = defaultDisplayNames[uname] ?? uname;
      await _clearFailedAttempts(uname);
      await saveSession(uname, displayName: dName, role: uname);
      return true;
    }

    await _recordFailedAttempt(uname);
    return false;
  }

  static bool checkPassword(String username, String password) {
    final uname = normalizeUsername(username);
    final pwd = password.trim();
    final acc = _accountDetails?[uname];
    if (acc != null) return verifyPassword(pwd, acc.password);
    final def = _defaults[uname];
    return def != null && verifyPassword(pwd, def);
  }

  static Future<void> changePassword(String username, String newPassword) async {
    final uname = normalizeUsername(username);
    final nPass = newPassword.trim();
    if (nPass.length < 6) {
      throw ArgumentError('Password minimal 6 karakter');
    }
    final hashedPass = hashPassword(nPass);
    final currentAcc = _accountDetails?[uname];
    final updatedAcc = AppAccount(
      username: uname,
      password: hashedPass,
      role: currentAcc?.role ?? uname,
      displayName: currentAcc?.displayName ?? defaultDisplayNames[uname] ?? uname,
    );

    _accountDetails ??= {};
    _accountDetails![uname] = updatedAcc;
    await _saveAccountsToCache();

    final dbData = {
      'username': uname,
      'password': hashedPass,
      'role': updatedAcc.role,
      'display_name': updatedAcc.displayName,
      'updated_at': DateTime.now().toIso8601String(),
    };

    // Kirim ke Supabase atau antrekan ke SyncService
    if (SyncService.isOnline) {
      try {
        final client = _supabase;
        if (client != null) {
          await client.from('accounts').upsert(dbData, onConflict: 'username');
          await DataService.broadcastDataChange('accounts');
        }
      } catch (e) {
        await SyncService.enqueueAction(
          actionType: SyncActionType.upsert,
          table: 'accounts',
          data: dbData,
          targetId: uname,
        );
      }
    } else {
      await SyncService.enqueueAction(
        actionType: SyncActionType.upsert,
        table: 'accounts',
        data: dbData,
        targetId: uname,
      );
    }
  }

  static Future<void> saveAccount(AppAccount account) async {
    final uname = normalizeUsername(account.username);
    final rawPass = account.password.trim();
    final safePass = rawPass.startsWith('sha256\$') ? rawPass : hashPassword(rawPass);
    final acc = AppAccount(
      username: uname,
      password: safePass,
      role: account.role.trim().toUpperCase(),
      displayName: account.displayName.trim().isEmpty ? uname : account.displayName.trim(),
    );

    _accountDetails ??= {};
    _accountDetails![uname] = acc;
    await _saveAccountsToCache();

    final dbData = {
      'username': uname,
      'password': acc.password,
      'role': acc.role,
      'display_name': acc.displayName,
      'updated_at': DateTime.now().toIso8601String(),
    };

    if (SyncService.isOnline) {
      try {
        final client = _supabase;
        if (client != null) {
          await client.from('accounts').upsert(dbData, onConflict: 'username');
          await DataService.broadcastDataChange('accounts');
        }
      } catch (e) {
        await SyncService.enqueueAction(
          actionType: SyncActionType.upsert,
          table: 'accounts',
          data: dbData,
          targetId: uname,
        );
      }
    } else {
      await SyncService.enqueueAction(
        actionType: SyncActionType.upsert,
        table: 'accounts',
        data: dbData,
        targetId: uname,
      );
    }
  }

  static Future<void> deleteAccount(String username) async {
    final uname = normalizeUsername(username);
    if (uname == 'ADMIN') return;

    _accountDetails?.remove(uname);
    await _saveAccountsToCache();

    if (SyncService.isOnline) {
      try {
        final client = _supabase;
        if (client != null) {
          await client.from('accounts').delete().eq('username', uname);
          await DataService.broadcastDataChange('accounts');
        }
      } catch (e) {
        await SyncService.enqueueAction(
          actionType: SyncActionType.delete,
          table: 'accounts',
          targetId: uname,
        );
      }
    } else {
      await SyncService.enqueueAction(
        actionType: SyncActionType.delete,
        table: 'accounts',
        targetId: uname,
      );
    }
  }

  static Future<void> resetAccounts() async {
    _accountDetails = {};
    for (final e in _defaults.entries) {
      _accountDetails![e.key] = AppAccount(
        username: e.key,
        password: e.value,
        role: e.key,
        displayName: defaultDisplayNames[e.key] ?? e.key,
      );
    }
    await _saveAccountsToCache();

    final seedData = _defaults.entries.map((e) => {
      'username': e.key,
      'password': e.value,
      'role': e.key,
      'display_name': defaultDisplayNames[e.key] ?? e.key,
      'updated_at': DateTime.now().toIso8601String(),
    }).toList();

    if (SyncService.isOnline) {
      try {
        final client = _supabase;
        if (client != null) {
          await client.from('accounts').upsert(seedData, onConflict: 'username');
          await DataService.broadcastDataChange('accounts');
        }
      } catch (e) {
        for (final item in seedData) {
          await SyncService.enqueueAction(
            actionType: SyncActionType.upsert,
            table: 'accounts',
            data: item,
            targetId: item['username']?.toString(),
          );
        }
      }
    } else {
      for (final item in seedData) {
        await SyncService.enqueueAction(
          actionType: SyncActionType.upsert,
          table: 'accounts',
          data: item,
          targetId: item['username']?.toString(),
        );
      }
    }
  }

  static Future<void> saveSession(String uname, {String? displayName, String? role}) async {
    final normalized = normalizeUsername(uname);
    final dName = displayName ?? getDisplayName(normalized);
    final r = role ?? getRole(normalized);
    final p = await _sp;
    await Future.wait([
      p.setBool(_keyLoggedIn, true),
      p.setString(_keyUserName, normalized),
      p.setString(_keyDisplayName, dName),
      p.setString(_keyUserRole, r),
    ]);
  }

  static Future<bool> isLoggedIn() async {
    final p = await _sp;
    return p.getBool(_keyLoggedIn) ?? false;
  }

  static Future<void> logout() async {
    final p = await _sp;
    await Future.wait([
      p.remove(_keyLoggedIn),
      p.remove(_keyUserName),
      p.remove(_keyDisplayName),
      p.remove(_keyUserRole),
    ]);
  }

  static Future<String?> getUserName() async {
    final p = await _sp;
    return p.getString(_keyUserName);
  }

  static Future<String> getCurrentDisplayName() async {
    final p = await _sp;
    final saved = p.getString(_keyDisplayName);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved;
    }
    final uname = p.getString(_keyUserName);
    if (uname != null && uname.isNotEmpty) {
      return getDisplayName(uname);
    }
    return '';
  }

  static Future<String> getCurrentUserRole() async {
    final p = await _sp;
    final saved = p.getString(_keyUserRole);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved;
    }
    final uname = p.getString(_keyUserName);
    if (uname != null && uname.isNotEmpty) {
      return getRole(uname);
    }
    return 'SEKBID';
  }
}
