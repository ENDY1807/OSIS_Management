import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/models.dart';
import '../services/data_service.dart';
import '../services/sync_service.dart';
import '../services/localization_service.dart';

class DashboardScreen extends StatefulWidget {
  final String username;
  final Function(int tabIndex)? onNavigateTab;

  const DashboardScreen({
    super.key,
    required this.username,
    this.onNavigateTab,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<AnggotaOsis> _anggotaList = [];
  List<Proker> _prokerList = [];
  List<AgendaOsis> _agendaList = [];
  List<KasOsisTransaksi> _transaksiList = [];
  List<PengumumanOsis> _pengumumanList = [];

  bool _loading = true;
  StreamSubscription<String>? _dataSub;

  DateTime _calendarMonth = DateTime(DateTime.now().year, DateTime.now().month);

  final _currencyFmt = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
    _dataSub = DataService.onDataChanged.listen((table) {
      if (mounted) _loadDashboardData(silent: true);
    });
  }

  @override
  void dispose() {
    _dataSub?.cancel();
    super.dispose();
  }

  Future<void> _loadDashboardData({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final ang = await DataService.getAnggotaOsis();
      final prk = await DataService.getProker();
      final agd = await DataService.getAgenda();
      final trx = await DataService.getKasTransaksi();
      final pgm = await DataService.getPengumuman();

      if (!mounted) return;
      setState(() {
        _anggotaList = ang;
        _prokerList = prk;
        _agendaList = agd;
        _transaksiList = trx;
        _pengumumanList = pgm;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _saldoKas {
    int masuk = 0;
    int keluar = 0;
    for (final t in _transaksiList) {
      if (t.jenis.toLowerCase() == 'masuk') {
        masuk += t.nominal;
      } else {
        keluar += t.nominal;
      }
    }
    return masuk - keluar;
  }

  int get _prokerSelesai => _prokerList.where((p) => p.status.toLowerCase().contains('selesai')).length;
  int get _prokerBerjalan => _prokerList.where((p) => p.status.toLowerCase().contains('jalan') || p.status.toLowerCase().contains('proses')).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    if (_loading && _prokerList.isEmpty && _anggotaList.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final isDesktop = MediaQuery.of(context).size.width >= 800;
    final pagePad = isDesktop ? 24.0 : 16.0;

    return RefreshIndicator(
      onRefresh: () async {
        await SyncService.checkAndSync();
        await _loadDashboardData(silent: true);
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(pagePad),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Stat Overview Cards (Clean, tabular KPI grid)
                _buildStatCards(theme, isDark, primary),
                const SizedBox(height: 20),

                // 2. Perkembangan Proker (Chart) & Kalender Agenda
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 850) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: _buildProkerChartCard(theme, isDark, primary)),
                          const SizedBox(width: 16),
                          Expanded(flex: 5, child: _buildCalendarAgendaCard(theme, isDark, primary)),
                        ],
                      );
                    } else {
                      return Column(
                        children: [
                          _buildProkerChartCard(theme, isDark, primary),
                          const SizedBox(height: 16),
                          _buildCalendarAgendaCard(theme, isDark, primary),
                        ],
                      );
                    }
                  },
                ),
                const SizedBox(height: 20),

                // 3. Pengumuman OSIS (jika ada)
                _buildPengumumanSection(theme, isDark, primary),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCards(ThemeData theme, bool isDark, Color primary) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final count = isNarrow ? 2 : 4;
        final cardWidth = (constraints.maxWidth - (count - 1) * 12) / count;

        final cards = [
          _buildMetricTile(
            title: LocalizationService.txt('Saldo Kas OSIS', 'Treasury Balance'),
            value: _currencyFmt.format(_saldoKas),
            subtitle: LocalizationService.txt('Transparansi Keuangan', 'Financial Transparency'),
            dotColor: isDark ? const Color(0xFF4CC38A) : const Color(0xFF16A34A),
            isDark: isDark,
            onTap: () => widget.onNavigateTab?.call(5),
          ),
          _buildMetricTile(
            title: LocalizationService.txt('Total Pengurus', 'Total Members'),
            value: '${_anggotaList.length}',
            subtitle: '${_anggotaList.where((a) => a.aktif).length} ${LocalizationService.txt('Anggota Aktif', 'Active Members')}',
            dotColor: primary,
            isDark: isDark,
            onTap: () => widget.onNavigateTab?.call(1),
          ),
          _buildMetricTile(
            title: LocalizationService.txt('Program Kerja', 'Work Plan'),
            value: '$_prokerSelesai / ${_prokerList.length}',
            subtitle: '$_prokerBerjalan ${LocalizationService.txt('Sedang Berjalan', 'In Progress')}',
            dotColor: isDark ? const Color(0xFFA1A1A6) : const Color(0xFF737373),
            isDark: isDark,
            onTap: () => widget.onNavigateTab?.call(2),
          ),
          _buildMetricTile(
            title: LocalizationService.txt('Agenda Terdekat', 'Upcoming Agenda'),
            value: '${_agendaList.where((a) => a.status != 'Selesai').length}',
            subtitle: LocalizationService.txt('Kegiatan Terjadwal', 'Scheduled Events'),
            dotColor: const Color(0xFFD97706),
            isDark: isDark,
            onTap: () => widget.onNavigateTab?.call(3),
          ),
        ];

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((c) => SizedBox(width: cardWidth, child: c)).toList(),
        );
      },
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtitle,
    required Color dotColor,
    required bool isDark,
    VoidCallback? onTap,
  }) {
    final hairline = isDark ? const Color(0xFFEDEDED).withAlpha(20) : const Color(0xFF171717).withAlpha(20);
    final cardBg = isDark ? const Color(0xFF19191B) : Colors.white;
    final primaryText = isDark ? const Color(0xFFEDEDED) : const Color(0xFF171717);
    final secondaryText = isDark ? const Color(0xFFA1A1A6) : const Color(0xFF525252);
    final mutedText = isDark ? const Color(0xFF85858B) : const Color(0xFF737373);

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: hairline, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: secondaryText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: primaryText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: mutedText,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Modern Area Chart for Proker Progress (Matching reference style)
  Widget _buildProkerChartCard(ThemeData theme, bool isDark, Color primary) {
    final total = _prokerList.length;
    final selesai = _prokerSelesai;

    // Hitung data per bulan (Jan - Des: 1..12)
    final rencanaPerBulan = List<double>.filled(12, 0);
    final realisasiPerBulan = List<double>.filled(12, 0);

    for (final p in _prokerList) {
      final rBulan = (p.tanggalRencana.month - 1).clamp(0, 11);
      rencanaPerBulan[rBulan] += 1;

      if (p.status.toLowerCase().contains('selesai')) {
        final realBulan = ((p.tanggalRealisasi ?? p.tanggalRencana).month - 1).clamp(0, 11);
        realisasiPerBulan[realBulan] += 1;
      }
    }

    // Jika data kosong, tampilkan garis 0 yang rapi
    double maxVal = 0;
    for (int i = 0; i < 12; i++) {
      if (rencanaPerBulan[i] > maxVal) maxVal = rencanaPerBulan[i];
      if (realisasiPerBulan[i] > maxVal) maxVal = realisasiPerBulan[i];
    }
    final double maxY = maxVal <= 4 ? 5 : (maxVal * 1.25).ceilToDouble();
    final double intervalY = maxY <= 6 ? 1 : (maxY / 4).ceilToDouble();

    final rencanaSpots = List.generate(12, (i) => FlSpot(i + 1.0, rencanaPerBulan[i]));
    final realisasiSpots = List.generate(12, (i) => FlSpot(i + 1.0, realisasiPerBulan[i]));

    final hairline = isDark ? const Color(0xFFEDEDED).withAlpha(20) : const Color(0xFF171717).withAlpha(20);
    final cardBg = isDark ? const Color(0xFF19191B) : Colors.white;
    final primaryText = isDark ? const Color(0xFFEDEDED) : const Color(0xFF171717);
    final secondaryText = isDark ? const Color(0xFFA1A1A6) : const Color(0xFF525252);
    final mutedText = isDark ? const Color(0xFF85858B) : const Color(0xFF737373);
    final completedColor = isDark ? const Color(0xFF4CC38A) : const Color(0xFF16A34A);
    final plannedColor = mutedText;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: hairline, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  LocalizationService.txt('Tren Program Kerja OSIS', 'Work Plan Progress Trend'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: primaryText,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => widget.onNavigateTab?.call(2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    LocalizationService.txt('Lihat semua', 'View all'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Legend
          Row(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 2,
                    decoration: BoxDecoration(
                      color: plannedColor,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${LocalizationService.txt('Target Rencana', 'Planned')} ($total)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: secondaryText,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 2,
                    decoration: BoxDecoration(
                      color: completedColor,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${LocalizationService.txt('Realisasi Selesai', 'Completed')} ($selesai)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: primaryText,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Area Chart Widget
          SizedBox(
            height: 240,
            child: LineChart(
              LineChartData(
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touchedSpots) {
                      const months = [
                        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
                      ];
                      return touchedSpots.map((spot) {
                        final monthName = months[(spot.x.toInt() - 1).clamp(0, 11)];
                        final isCompleted = spot.barIndex == 0;
                        final label = isCompleted
                            ? LocalizationService.txt('Selesai', 'Completed')
                            : LocalizationService.txt('Rencana', 'Planned');
                        return LineTooltipItem(
                          '$monthName: ${spot.y.toInt()} $label',
                          TextStyle(
                            color: isCompleted ? completedColor : secondaryText,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: intervalY,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: hairline,
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      interval: intervalY,
                      getTitlesWidget: (value, meta) {
                        if (value < 0 || value > maxY) return const SizedBox.shrink();
                        return Text(
                          value.toInt().toString(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                          textAlign: TextAlign.right,
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 52,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        const months = [
                          'January', 'February', 'March', 'April', 'May', 'June',
                          'July', 'August', 'September', 'October', 'November', 'December'
                        ];
                        final idx = value.toInt() - 1;
                        if (idx >= 0 && idx < months.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Transform.rotate(
                              angle: -0.75, // Miring ~43 derajat persis referensi gambar
                              alignment: Alignment.centerRight,
                              child: Text(
                                months[idx],
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border(
                    bottom: BorderSide(
                      color: hairline,
                      width: 1,
                    ),
                  ),
                ),
                minX: 1,
                maxX: 12,
                minY: 0,
                maxY: maxY,
                lineBarsData: [
                  // Lead Series (Realisasi Selesai)
                  LineChartBarData(
                    spots: realisasiSpots,
                    isCurved: false,
                    color: completedColor,
                    barWidth: 2.0,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: completedColor.withAlpha(isDark ? 36 : 24),
                    ),
                  ),
                  // Secondary Series (Target Rencana)
                  LineChartBarData(
                    spots: rencanaSpots,
                    isCurved: false,
                    color: plannedColor,
                    barWidth: 1.5,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: plannedColor.withAlpha(isDark ? 18 : 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Modern Interactive Calendar for Agenda Terdekat
  Widget _buildCalendarAgendaCard(ThemeData theme, bool isDark, Color primary) {
    final now = DateTime.now();
    final year = _calendarMonth.year;
    final month = _calendarMonth.month;
    final firstDayOfMonth = DateTime(year, month, 1);
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    // 1 = Monday, 7 = Sunday
    final startingWeekday = firstDayOfMonth.weekday;

    // Filter agenda by dates in this month
    final agendaDates = <int, List<AgendaOsis>>{};
    for (final ag in _agendaList) {
      if (ag.waktuMulai.year == year && ag.waktuMulai.month == month) {
        agendaDates.putIfAbsent(ag.waktuMulai.day, () => []).add(ag);
      }
    }

    final hairline = isDark ? const Color(0xFFEDEDED).withAlpha(20) : const Color(0xFF171717).withAlpha(20);
    final cardBg = isDark ? const Color(0xFF19191B) : Colors.white;
    final raisedBg = isDark ? const Color(0xFF232325) : const Color(0xFFF4F4F5);
    final primaryText = isDark ? const Color(0xFFEDEDED) : const Color(0xFF171717);
    final secondaryText = isDark ? const Color(0xFFA1A1A6) : const Color(0xFF525252);
    final mutedText = isDark ? const Color(0xFF85858B) : const Color(0xFF737373);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: hairline, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Calendar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    LocalizationService.txt('Kalender Agenda', 'Agenda Calendar'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: primaryText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('MMMM yyyy', LocalizationService.currentLocale.value.languageCode).format(_calendarMonth),
                    style: TextStyle(
                      fontSize: 12,
                      color: secondaryText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      setState(() {
                        _calendarMonth = DateTime(_calendarMonth.year, _calendarMonth.month - 1);
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: raisedBg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: hairline),
                      ),
                      child: Icon(Icons.chevron_left_rounded, size: 18, color: secondaryText),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      setState(() {
                        _calendarMonth = DateTime(_calendarMonth.year, _calendarMonth.month + 1);
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: raisedBg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: hairline),
                      ),
                      child: Icon(Icons.chevron_right_rounded, size: 18, color: secondaryText),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Days of Week Header
          Row(
            children: (LocalizationService.isEn
                    ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                    : const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'])
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Text(
                        d,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const Divider(height: 16),

          // Calendar Grid (6 rows max)
          Builder(
            builder: (context) {
              final totalCells = ((startingWeekday - 1) + daysInMonth + 6) ~/ 7 * 7;
              final rows = <Widget>[];

              for (int i = 0; i < totalCells; i += 7) {
                final dayCells = <Widget>[];
                for (int j = 0; j < 7; j++) {
                  final index = i + j;
                  final dayNum = index - (startingWeekday - 1) + 1;
                  final isValidDay = dayNum >= 1 && dayNum <= daysInMonth;

                  if (!isValidDay) {
                    dayCells.add(const Expanded(child: SizedBox(height: 34)));
                    continue;
                  }

                  final isToday = now.year == year && now.month == month && now.day == dayNum;
                  final hasAgenda = agendaDates.containsKey(dayNum);
                  final agendasOnDay = agendaDates[dayNum] ?? [];

                  dayCells.add(
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          _showAgendaDialog(DateTime(year, month, dayNum), agendasOnDay);
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          height: 36,
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: isToday
                                ? primary.withAlpha(isDark ? 36 : 20)
                                : (hasAgenda ? raisedBg : Colors.transparent),
                            borderRadius: BorderRadius.circular(8),
                            border: isToday
                                ? Border.all(color: primary, width: 1)
                                : null,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                '$dayNum',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: (isToday || hasAgenda) ? FontWeight.w600 : FontWeight.w400,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                  color: isToday ? primary : primaryText,
                                ),
                              ),
                              if (hasAgenda)
                                Positioned(
                                  bottom: 4,
                                  child: Container(
                                    width: 4,
                                    height: 4,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFD97706),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }
                rows.add(Row(children: dayCells));
              }

              return Column(children: rows);
            },
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(color: Color(0xFFD97706), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    LocalizationService.txt('Titik kuning = Ada agenda', 'Yellow dot = Has agenda'),
                    style: TextStyle(fontSize: 12, color: mutedText),
                  ),
                ],
              ),
              InkWell(
                onTap: () => widget.onNavigateTab?.call(3),
                child: Text(
                  LocalizationService.txt('Buka Kalender Lengkap', 'Open Full Calendar'),
                  style: TextStyle(fontSize: 12, color: primary, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAgendaDialog(DateTime date, List<AgendaOsis> agendas) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateStr = DateFormat('EEEE, d MMMM yyyy', LocalizationService.currentLocale.value.languageCode).format(date);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withAlpha(100),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.event_note_rounded, color: Color(0xFFF59E0B), size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          LocalizationService.txt('Agenda Kegiatan OSIS', 'OSIS Event Agenda'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          dateStr,
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(height: 24),
              if (agendas.isEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.event_busy_rounded, size: 48, color: isDark ? Colors.white30 : Colors.black26),
                        const SizedBox(height: 10),
                        Text(
                          LocalizationService.txt('Tidak ada agenda pada tanggal ini.', 'No agenda on this date.'),
                          style: TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: agendas.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final a = agendas[index];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B).withAlpha(isDark ? 40 : 25),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.schedule_rounded, color: Color(0xFFF59E0B), size: 18),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          a.judul,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.withAlpha(isDark ? 50 : 25),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          a.status,
                                          style: const TextStyle(fontSize: 10, color: Colors.blueAccent, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${LocalizationService.txt('Waktu', 'Time')}: ${DateFormat('HH:mm').format(a.waktuMulai)}${a.waktuSelesai != null ? ' - ${DateFormat('HH:mm').format(a.waktuSelesai!)}' : ''}',
                                    style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                                  ),
                                  Text(
                                    '${LocalizationService.txt('Lokasi', 'Location')}: ${a.lokasi}',
                                    style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                                  ),
                                  if (a.deskripsi.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      a.deskripsi,
                                      style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onNavigateTab?.call(3);
                  },
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  label: Text(LocalizationService.txt('Buka Menu Agenda & Tambah Agenda', 'Open Agenda Menu & Add Event')),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPengumumanSection(ThemeData theme, bool isDark, Color primary) {
    final pinned = _pengumumanList.where((p) => p.isPinned).toList();
    final latest = pinned.isNotEmpty ? pinned.first : (_pengumumanList.isNotEmpty ? _pengumumanList.first : null);

    if (latest == null) return const SizedBox.shrink();

    final hairline = isDark ? const Color(0xFFEDEDED).withAlpha(20) : const Color(0xFF171717).withAlpha(20);
    final cardBg = isDark ? const Color(0xFF19191B) : Colors.white;
    final primaryText = isDark ? const Color(0xFFEDEDED) : const Color(0xFF171717);
    final secondaryText = isDark ? const Color(0xFFA1A1A6) : const Color(0xFF525252);
    final mutedText = isDark ? const Color(0xFF85858B) : const Color(0xFF737373);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: hairline, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.campaign_outlined, color: primary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  latest.isPinned
                      ? LocalizationService.txt('Pengumuman Penting OSIS', 'Important OSIS Announcement')
                      : LocalizationService.txt('Pengumuman Terbaru', 'Latest Announcement'),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: primaryText),
                ),
              ),
              Text(
                DateFormat('d MMM yyyy', LocalizationService.currentLocale.value.languageCode).format(latest.tanggal),
                style: TextStyle(fontSize: 12, color: mutedText, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            latest.judul,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: primaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            latest.isi,
            style: TextStyle(fontSize: 13, height: 1.4, color: secondaryText),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${LocalizationService.txt('Dari', 'From')}: ${latest.pengirim} (${latest.rolePengirim})',
                  style: TextStyle(fontSize: 12, color: mutedText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => widget.onNavigateTab?.call(6),
                child: Text(
                  LocalizationService.txt('Buka Semua', 'View All'),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: primary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
