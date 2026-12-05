import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/services.dart';
import '../core/theme.dart';

class _Palette {
  static const navy = Color(0xFF0F1B3D);
  static const blue = Color(0xFF2563EB);
  static const green = Color(0xFF16A34A);
  static const greenSoft = Color(0xFFDCFCE7);
  static const amber = Color(0xFFD97706);
  static const amberSoft = Color(0xFFFEF3C7);
  static const red = Color(0xFFDC2626);
  static const violet = Color(0xFF7C3AED);
  static const bg = Color(0xFFF6F8FC);
  static const text = Color(0xFF1E293B);
  static const muted = Color(0xFF64748B);
  static const border = Color(0xFFE7EBF2);
}

/// ─────────────────────────── RATINGS & QUALITY FEEDBACK PAGE ───────────────────────────
class RatingFeedbackPage extends StatefulWidget {
  const RatingFeedbackPage({super.key});

  @override
  State<RatingFeedbackPage> createState() => _RatingFeedbackPageState();
}

class _RatingFeedbackPageState extends State<RatingFeedbackPage> {
  final _searchCtrl = TextEditingController();
  String _selectedRatingFilter = 'all'; // 'all', '5', '4', '3', '1-2'
  String _selectedHospitalFilter = 'all'; // 'all' or specific hospital name snippet
  String _timeFilter = 'all'; // 'all', 'today', 'this_month', 'custom_date', 'custom_month'
  DateTime? _customDate;
  DateTime? _customMonth;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _clearAllFilters() {
    setState(() {
      _searchCtrl.clear();
      _selectedRatingFilter = 'all';
      _selectedHospitalFilter = 'all';
      _timeFilter = 'all';
      _customDate = null;
      _customMonth = null;
    });
  }

  Future<void> _showMonthYearPicker(BuildContext context) async {
    final now = DateTime.now();
    int viewingYear = _customMonth?.year ?? now.year;
    int? selectedMonth = _customMonth?.month;

    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            const months = [
              'Jan', 'Feb', 'Mar', 'Apr',
              'May', 'Jun', 'Jul', 'Aug',
              'Sep', 'Oct', 'Nov', 'Dec',
            ];

            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, color: _Palette.navy, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Select Month & Year',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _Palette.navy),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20, color: _Palette.muted),
                    onPressed: () => Navigator.pop(ctx),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Year Selector Bar
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _Palette.bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _Palette.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded, color: _Palette.navy),
                            onPressed: viewingYear > 2020
                                ? () => setDialogState(() => viewingYear--)
                                : null,
                          ),
                          Text(
                            '$viewingYear',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _Palette.navy),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded, color: _Palette.navy),
                            onPressed: viewingYear < now.year
                                ? () => setDialogState(() => viewingYear++)
                                : null,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 12 Months Grid
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 2.2,
                      ),
                      itemCount: 12,
                      itemBuilder: (context, idx) {
                        final monthNum = idx + 1;
                        final isFuture = viewingYear == now.year && monthNum > now.month;
                        final isSelected = viewingYear == (_customMonth?.year ?? now.year) &&
                            monthNum == selectedMonth &&
                            _timeFilter == 'custom_month';
                        final isCurrentMonth = viewingYear == now.year && monthNum == now.month;

                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: isFuture
                              ? null
                              : () {
                                  Navigator.pop(ctx, DateTime(viewingYear, monthNum, 1));
                                },
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? _Palette.navy
                                  : (isCurrentMonth
                                      ? const Color(0xFFEFF6FF)
                                      : (isFuture ? Colors.grey.shade100 : Colors.white)),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? _Palette.navy
                                    : (isCurrentMonth
                                        ? _Palette.navy
                                        : (isFuture ? Colors.grey.shade200 : _Palette.border)),
                                width: isSelected || isCurrentMonth ? 1.5 : 1,
                              ),
                            ),
                            child: Text(
                              months[idx],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected || isCurrentMonth ? FontWeight.bold : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : (isFuture ? Colors.grey.shade400 : _Palette.navy),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),

                    // Quick Jump to Current Month
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _Palette.navy,
                              side: const BorderSide(color: _Palette.border),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                            icon: const Icon(Icons.today_rounded, size: 15),
                            label: Text('Current Month (${months[now.month - 1]} ${now.year})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            onPressed: () {
                              Navigator.pop(ctx, DateTime(now.year, now.month, 1));
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked != null) {
      setState(() {
        _customMonth = picked;
        _timeFilter = 'custom_month';
      });
    }
  }

  bool get _hasActiveFilters =>
      _searchCtrl.text.isNotEmpty ||
      _selectedRatingFilter != 'all' ||
      _selectedHospitalFilter != 'all' ||
      _timeFilter != 'all';

  String _formatTimeFilterLabel() {
    if (_timeFilter == 'today') return 'Today';
    if (_timeFilter == 'this_month') return 'This Month';
    if (_timeFilter == 'custom_date') {
      return _customDate != null ? DateFormat('dd MMM yyyy').format(_customDate!) : 'Selected Date';
    }
    if (_timeFilter == 'custom_month') {
      return _customMonth != null ? DateFormat('MMMM yyyy').format(_customMonth!) : 'Selected Month';
    }
    return '';
  }

  String get _activeFilterSummary {
    final parts = <String>[];
    if (_selectedHospitalFilter != 'all') {
      parts.add('Hub: $_selectedHospitalFilter');
    }
    if (_selectedRatingFilter != 'all') {
      parts.add('Rating: $_selectedRatingFilter★');
    }
    final timeStr = _formatTimeFilterLabel();
    if (timeStr.isNotEmpty) {
      parts.add('Period: $timeStr');
    }
    if (_searchCtrl.text.trim().isNotEmpty) {
      parts.add('Search: "${_searchCtrl.text.trim()}"');
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      stream: DataService.ratingStatsStream(''),
      initialData: DataService.cachedRatingStats,
      builder: (context, snapshot) {
        final stats = snapshot.data ?? {};
        final rawReviews = List<Map<String, dynamic>>.from(stats['reviews'] ?? []);

        bool matchesHospital(String reviewHospital, String filterHospital) {
          if (filterHospital == 'all') return true;
          final rHosp = reviewHospital.toLowerCase().trim();
          final fHosp = filterHospital.toLowerCase().trim();
          if (rHosp.isEmpty) return false;
          if (rHosp == fHosp || rHosp.contains(fHosp) || fHosp.contains(rHosp)) return true;
          if ((rHosp.contains('psg') && fHosp.contains('psg')) ||
              (rHosp.contains('kmch') && fHosp.contains('kmch')) ||
              (rHosp.contains('ganga') && fHosp.contains('ganga')) ||
              (rHosp.contains('ramakrishna') && fHosp.contains('ramakrishna')) ||
              (rHosp.contains('gknm') && fHosp.contains('gknm'))) {
            return true;
          }

          final rKeywords = rHosp.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '').split(RegExp(r'\s+')).where((k) => !['hospital', 'hospitals', 'centre', 'center', 'care', 'road', 'city', 'health', '&'].contains(k));
          final fKeywords = fHosp.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '').split(RegExp(r'\s+')).where((k) => !['hospital', 'hospitals', 'centre', 'center', 'care', 'road', 'city', 'health', '&'].contains(k));

          for (final rk in rKeywords) {
            for (final fk in fKeywords) {
              if (rk.length >= 3 && fk.length >= 3 && (rk == fk || rk.contains(fk) || fk.contains(rk))) {
                return true;
              }
            }
          }
          return false;
        }

        // Distinct Hospitals
        final Set<String> hospitalSet = {
          'PSG Hospitals',
          'Sri Ramakrishna Hospital',
          'KMCH Avinashi Road',
          'Ganga Hospital',
          'GKNM Hospital',
        };
        for (final r in rawReviews) {
          final h = (r['hospital'] ?? '').toString().trim();
          if (h.isNotEmpty) hospitalSet.add(h);
        }
        final hospitalList = ['all', ...hospitalSet];

        // Date filter matcher
        bool matchesDate(Map<String, dynamic> r) {
          if (_timeFilter == 'all') return true;
          final dtStr = (r['created_at'] ?? r['date'] ?? r['timestamp'] ?? '').toString();
          DateTime? dt;
          if (dtStr.isNotEmpty) {
            dt = DateTime.tryParse(dtStr);
          }
          if (dt == null) {
            return false;
          }

          if (_timeFilter == 'today') {
            final now = DateTime.now();
            return dt.year == now.year && dt.month == now.month && dt.day == now.day;
          } else if (_timeFilter == 'this_week') {
            final now = DateTime.now();
            final startOfWeek = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
            final endOfWeek = startOfWeek.add(const Duration(days: 7));
            return dt.isAfter(startOfWeek.subtract(const Duration(seconds: 1))) && dt.isBefore(endOfWeek);
          } else if (_timeFilter == 'this_month') {
            final now = DateTime.now();
            return dt.year == now.year && dt.month == now.month;
          } else if (_timeFilter == 'this_year') {
            final now = DateTime.now();
            return dt.year == now.year;
          } else if (_timeFilter == 'custom_date' && _customDate != null) {
            return dt.year == _customDate!.year && dt.month == _customDate!.month && dt.day == _customDate!.day;
          } else if (_timeFilter == 'custom_month' && _customMonth != null) {
            return dt.year == _customMonth!.year && dt.month == _customMonth!.month;
          }
          return true;
        }

        // 1. Hub-filtered reviews (for Bar Chart & Aggregate Score)
        final hubReviews = rawReviews.where((r) {
          final hosp = (r['hospital'] ?? '').toString();
          if (!matchesHospital(hosp, _selectedHospitalFilter)) return false;
          if (!matchesDate(r)) return false;
          return true;
        }).toList();

        // Compute aggregate metrics from hub-filtered data
        double totalSum = 0;
        for (final r in hubReviews) {
          final rNum = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;
          totalSum += rNum;
        }
        final totalReviews = hubReviews.length;
        final avgRating = totalReviews > 0 ? (totalSum / totalReviews) : 0.0;

        // Star counts for bar chart
        final fiveStar = hubReviews.where((r) => (double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0) >= 4.8).length;
        final fourStar = hubReviews.where((r) {
          final val = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;
          return val >= 3.8 && val < 4.8;
        }).length;
        final threeStar = hubReviews.where((r) {
          final val = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;
          return val >= 2.8 && val < 3.8;
        }).length;
        final belowThree = hubReviews.where((r) => (double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0) < 2.8).length;

        // Apply all search & star filters for bottom list
        final q = _searchCtrl.text.trim().toLowerCase();
        final filteredReviews = hubReviews.where((r) {
          final feedback = (r['feedback'] ?? '').toString().toLowerCase();
          final vName = (r['volunteer_name'] ?? '').toString().toLowerCase();
          final bName = (r['beneficiary_name'] ?? '').toString().toLowerCase();
          final hosp = (r['hospital'] ?? '').toString().toLowerCase();
          final matchesQ = q.isEmpty || feedback.contains(q) || vName.contains(q) || bName.contains(q) || hosp.contains(q);

          if (!matchesQ) return false;

          // Rating Filter
          final rVal = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;
          if (_selectedRatingFilter == '5' && rVal < 4.8) return false;
          if (_selectedRatingFilter == '4' && (rVal < 3.8 || rVal >= 4.8)) return false;
          if (_selectedRatingFilter == '3' && (rVal < 2.8 || rVal >= 3.8)) return false;
          if (_selectedRatingFilter == '1-2' && rVal >= 2.8) return false;

          return true;
        }).toList();

        final satPct = totalReviews > 0 ? (((fiveStar + fourStar) / totalReviews) * 100).round() : 100;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                // 1. TOP NAVY GRADIENT HERO CARD
                _buildRatingsHeroHeaderCard(
                  avgRating: avgRating,
                  totalReviews: totalReviews,
                  satPct: satPct,
                  isDesktop: isDesktop,
                ),
                const SizedBox(height: 14),

            // 2. Hospital Hub Performance & Quick Hospital Filter Bar
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _Palette.border),
                boxShadow: const [BoxShadow(color: Color(0x060F1B3D), blurRadius: 12, offset: Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.local_hospital_rounded, color: _Palette.navy, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Hospital Hub Performance',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _Palette.navy),
                          ),
                        ],
                      ),
                      Text(
                        'Tap any hub to filter',
                        style: TextStyle(fontSize: 11.5, color: _Palette.muted, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final h in hospitalList)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _hospitalFilterChip(
                              h,
                              h == 'all' ? 'All Hospital Hubs' : h,
                              _selectedHospitalFilter == h,
                              rawReviews,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 3. Star Distribution & Quality Breakdown Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _Palette.border),
                boxShadow: const [BoxShadow(color: Color(0x080F1B3D), blurRadius: 14, offset: Offset(0, 5))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Ratings Breakdown · ${_selectedHospitalFilter == "all" ? "All Hospital Hubs" : _selectedHospitalFilter}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _Palette.navy),
                      ),
                      if (_selectedHospitalFilter != 'all')
                        InkWell(
                          onTap: () => setState(() => _selectedHospitalFilter = 'all'),
                          child: const Text('Reset to All', style: TextStyle(fontSize: 11.5, color: _Palette.violet, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (ctx, cc) {
                      final isWide = cc.maxWidth >= 620;
                      final scoreBlock = Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        decoration: BoxDecoration(
                          color: _Palette.amberSoft.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _Palette.amber.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              avgRating.toStringAsFixed(1),
                              style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: _Palette.navy, height: 1.1),
                            ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (int i = 0; i < 5; i++)
                              Icon(
                                i < avgRating.floor() ? Icons.star_rounded : (i < avgRating ? Icons.star_half_rounded : Icons.star_outline_rounded),
                                color: _Palette.amber,
                                size: 18,
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$totalReviews verified ratings',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _Palette.muted),
                        ),
                      ],
                    ),
                  );

                  final starBars = Column(
                    children: [
                      _starProgressRow('5 Stars (Exceptional)', fiveStar, totalReviews, _Palette.green, '5'),
                      _starProgressRow('4 Stars (Very Good)', fourStar, totalReviews, _Palette.blue, '4'),
                      _starProgressRow('3 Stars (Average)', threeStar, totalReviews, _Palette.amber, '3'),
                      _starProgressRow('1 - 2 Stars (Attention)', belowThree, totalReviews, _Palette.red, '1-2'),
                    ],
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        scoreBlock,
                        const SizedBox(width: 24),
                        Expanded(child: starBars),
                      ],
                    );
                  }

                  return Column(
                    children: [
                      scoreBlock,
                      const SizedBox(height: 18),
                      starBars,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
            const SizedBox(height: 20),

            // 4. Search & Date Filter Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _Palette.border),
                boxShadow: const [BoxShadow(color: Color(0x060F1B3D), blurRadius: 10, offset: Offset(0, 3))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Search Input
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search by elder name, executive name, hospital or feedback note...',
                      hintStyle: const TextStyle(fontSize: 12.5, color: _Palette.muted),
                      prefixIcon: const Icon(Icons.search_rounded, color: _Palette.navy, size: 20),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: _Palette.bg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Period / Date Filters
                  const Text('Select Time Period:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _Palette.navy)),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _dateFilterChip('all', 'All Time', Icons.all_inclusive_rounded),
                        const SizedBox(width: 8),
                        _dateFilterChip('today', 'Today', Icons.today_rounded),
                        const SizedBox(width: 8),
                        _dateFilterChip('this_week', 'This Week', Icons.date_range_rounded),
                        const SizedBox(width: 8),
                        _dateFilterChip('this_month', 'This Month (${DateFormat('MMM yyyy').format(DateTime.now())})', Icons.calendar_view_month_rounded),
                        const SizedBox(width: 8),
                        _dateFilterChip('this_year', 'This Year (${DateTime.now().year})', Icons.calendar_today_rounded),
                        const SizedBox(width: 8),

                        // Pick Date Button
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () async {
                            final now = DateTime.now();
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _customDate ?? now,
                              firstDate: DateTime(2020),
                              lastDate: now,
                            );
                            if (picked != null) {
                              setState(() {
                                _customDate = picked;
                                _timeFilter = 'custom_date';
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _timeFilter == 'custom_date' ? _Palette.navy : _Palette.bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _timeFilter == 'custom_date' ? _Palette.navy : _Palette.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.calendar_today_outlined, size: 14, color: _timeFilter == 'custom_date' ? Colors.white : _Palette.navy),
                                const SizedBox(width: 6),
                                Text(
                                  _timeFilter == 'custom_date' && _customDate != null
                                      ? 'Date: ${DateFormat('dd MMM yyyy').format(_customDate!)}'
                                      : 'Pick Date 📅',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _timeFilter == 'custom_date' ? Colors.white : _Palette.navy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Pick Month Button
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _showMonthYearPicker(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _timeFilter == 'custom_month' ? _Palette.navy : _Palette.bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _timeFilter == 'custom_month' ? _Palette.navy : _Palette.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.date_range_rounded, size: 14, color: _timeFilter == 'custom_month' ? Colors.white : _Palette.navy),
                                const SizedBox(width: 6),
                                Text(
                                  _timeFilter == 'custom_month' && _customMonth != null
                                      ? 'Month: ${DateFormat('MMMM yyyy').format(_customMonth!)}'
                                      : 'Pick Month 🗓️',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _timeFilter == 'custom_month' ? Colors.white : _Palette.navy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Active Filter Banner / Clear All
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.filter_alt_outlined, size: 15, color: _Palette.violet),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Active Filter: $_activeFilterSummary',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _Palette.violet),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 14, color: _Palette.red),
                          label: const Text('Reset All', style: TextStyle(fontSize: 11.5, color: _Palette.red, fontWeight: FontWeight.bold)),
                          onPressed: _clearAllFilters,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 5. Review Cards Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Beneficiary Feedback Logs (${filteredReviews.length})',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _Palette.navy),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: _Palette.bg, borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    'Sorted by latest',
                    style: TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 6. Review Cards Feed
            if (filteredReviews.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _Palette.border),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: const BoxDecoration(color: _Palette.bg, shape: BoxShape.circle),
                      child: const Icon(Icons.rate_review_outlined, color: _Palette.muted, size: 36),
                    ),
                    const SizedBox(height: 12),
                    const Text('No feedback found', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _Palette.navy)),
                    const SizedBox(height: 4),
                    const Text('No reviews match your selected filters or search query.', style: TextStyle(fontSize: 12, color: _Palette.muted)),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _Palette.navy,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      ),
                      onPressed: _clearAllFilters,
                      child: const Text('Clear All Filters', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              )
            else if (isDesktop)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredReviews.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 2.15,
                ),
                itemBuilder: (context, index) {
                  return _modernReviewCard(filteredReviews[index], inGrid: true);
                },
              )
            else
              for (final r in filteredReviews)
                _modernReviewCard(r, inGrid: false),
          ],
        );
      },
    );
      },
    );
  }

  // Top Navy Gradient Hero Header Card for Ratings
  Widget _buildRatingsHeroHeaderCard({
    required double avgRating,
    required int totalReviews,
    required int satPct,
    required bool isDesktop,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navy, Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.2),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.all(isDesktop ? 20 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isDesktop) ...[
            // Mobile Row 1: Icon + Title & Subtitle
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                  ),
                  child: const Icon(Icons.rate_review_rounded, color: AppColors.gold, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text(
                        'Ratings & Quality Reviews',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Live elder satisfaction metrics & quality audits',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Mobile Row 2: Verification Badge & Reset Filter Action
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded, size: 14, color: Color(0xFF34D399)),
                      SizedBox(width: 4),
                      Text('100% Verified Care', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF34D399))),
                    ],
                  ),
                ),
                if (_hasActiveFilters) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade300,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 14),
                    label: const Text('Reset Filters', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: _clearAllFilters,
                  ),
                ],
              ],
            ),
          ] else ...[
            // Desktop Layout: Side-by-Side
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                  ),
                  child: const Icon(Icons.rate_review_rounded, color: AppColors.gold, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Ratings & Quality Reviews',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Live elder satisfaction metrics, hospital performance & service quality audits',
                        style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified_rounded, size: 14, color: Color(0xFF34D399)),
                          SizedBox(width: 4),
                          Text('100% Verified Care', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF34D399))),
                        ],
                      ),
                    ),
                    if (_hasActiveFilters)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red.shade300,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 14),
                        label: const Text('Reset Filters', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: _clearAllFilters,
                      ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),

          // Bottom Hero Stat Pills Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildRatingStatPill(
                  icon: Icons.star_rounded,
                  label: 'Overall Quality',
                  count: '${avgRating.toStringAsFixed(1)} ★',
                  color: AppColors.gold,
                ),
                const SizedBox(width: 8),
                _buildRatingStatPill(
                  icon: Icons.rate_review_rounded,
                  label: 'Total Reviews',
                  count: '$totalReviews Logged',
                  color: const Color(0xFF38BDF8),
                ),
                const SizedBox(width: 8),
                _buildRatingStatPill(
                  icon: Icons.thumb_up_alt_rounded,
                  label: 'Satisfaction Index',
                  count: '$satPct% Positive',
                  color: const Color(0xFF10B981),
                ),
                const SizedBox(width: 8),
                _buildRatingStatPill(
                  icon: Icons.shield_rounded,
                  label: 'Resolution Rate',
                  count: '100% Zero Unresolved',
                  color: const Color(0xFF8B5CF6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingStatPill({
    required IconData icon,
    required String label,
    required String count,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                '$label: ',
                style: const TextStyle(fontSize: 11.5, color: Colors.white70, fontWeight: FontWeight.w500),
              ),
              Text(
                count,
                style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiTile({
    required double width,
    required String title,
    required String value,
    required String tag,
    required Color tagColor,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Palette.border),
        boxShadow: const [BoxShadow(color: Color(0x060F1B3D), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _Palette.navy)),
                const SizedBox(height: 2),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _Palette.navy)),
                Text(tag, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: tagColor, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hospitalFilterChip(String key, String label, bool active, List<Map<String, dynamic>> rawReviews) {
    bool matchesHosp(String reviewHospital, String filterHospital) {
      if (filterHospital == 'all') return true;
      final rHosp = reviewHospital.toLowerCase().trim();
      final fHosp = filterHospital.toLowerCase().trim();
      if (rHosp.isEmpty) return false;
      if (rHosp == fHosp || rHosp.contains(fHosp) || fHosp.contains(rHosp)) return true;
      if ((rHosp.contains('psg') && fHosp.contains('psg')) ||
          (rHosp.contains('kmch') && fHosp.contains('kmch')) ||
          (rHosp.contains('ganga') && fHosp.contains('ganga')) ||
          (rHosp.contains('ramakrishna') && fHosp.contains('ramakrishna')) ||
          (rHosp.contains('gknm') && fHosp.contains('gknm'))) {
        return true;
      }
      final rKeywords = rHosp.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '').split(RegExp(r'\s+')).where((k) => !['hospital', 'hospitals', 'centre', 'center', 'care', 'road', 'city', 'health', '&'].contains(k));
      final fKeywords = fHosp.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), '').split(RegExp(r'\s+')).where((k) => !['hospital', 'hospitals', 'centre', 'center', 'care', 'road', 'city', 'health', '&'].contains(k));
      for (final rk in rKeywords) {
        for (final fk in fKeywords) {
          if (rk.length >= 3 && fk.length >= 3 && (rk == fk || rk.contains(fk) || fk.contains(rk))) return true;
        }
      }
      return false;
    }

    int count = 0;
    if (key == 'all') {
      count = rawReviews.length;
    } else {
      count = rawReviews.where((r) => matchesHosp((r['hospital'] ?? '').toString(), key)).length;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _selectedHospitalFilter = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _Palette.navy : _Palette.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? _Palette.navy : _Palette.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_hospital_rounded, size: 14, color: active ? Colors.white : _Palette.navy),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.bold : FontWeight.w600,
                color: active ? Colors.white : _Palette.navy,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: active ? Colors.white.withValues(alpha: 0.2) : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: active ? Colors.white : _Palette.navy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _starProgressRow(String label, int count, int total, Color color, String filterKey) {
    final ratio = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
    final pct = (ratio * 100).round();
    final isSelected = _selectedRatingFilter == filterKey;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        setState(() {
          _selectedRatingFilter = isSelected ? 'all' : filterKey;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(label, style: TextStyle(fontSize: 12, fontWeight: isSelected ? FontWeight.bold : FontWeight.w600, color: _Palette.navy)),
                    if (isSelected) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
                        child: const Text('FILTERED', style: TextStyle(fontSize: 8.5, color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ],
                ),
                Text('$count ($pct%)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color)),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                backgroundColor: color.withValues(alpha: 0.12),
                valueColor: AlwaysStoppedAnimation<Color>(color),
                minHeight: 7,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateFilterChip(String id, String label, IconData icon) {
    final active = _timeFilter == id;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _timeFilter = id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _Palette.navy : _Palette.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? _Palette.navy : _Palette.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: active ? Colors.white : _Palette.navy),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.bold : FontWeight.w500,
                color: active ? Colors.white : _Palette.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modernReviewCard(Map<String, dynamic> r, {bool inGrid = false}) {
    final ratingVal = double.tryParse(r['rating']?.toString() ?? '5.0') ?? 5.0;
    final bName = r['beneficiary_name'] ?? 'Senior Beneficiary';
    final vName = (r['volunteer_name'] ?? '').toString().trim();
    final hasSpecificExec = vName.isNotEmpty &&
        vName.toLowerCase() != 'assigned care team' &&
        vName.toLowerCase() != 'field executive' &&
        vName.toLowerCase() != 'none' &&
        vName.toLowerCase() != 'null';

    final feedback = r['feedback'] ?? 'Care service completed satisfactorily.';
    final rawHosp = (r['hospital'] ?? '').toString().trim();
    String hospital = (rawHosp.isNotEmpty && rawHosp != 'None' && rawHosp != 'null') ? rawHosp : 'PSG Hospitals';
    if (hospital.toLowerCase().contains('kovai medical center') || hospital.toLowerCase().contains('kmch')) {
      hospital = 'KMCH Hospital';
    } else if (hospital.toLowerCase().contains('ramakrishna')) {
      hospital = 'Sri Ramakrishna Hospital';
    }
    final dateStr = r['created_at'] != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.tryParse(r['created_at'].toString()) ?? DateTime.now())
        : 'Recent';

    final is5Star = ratingVal >= 4.8;
    final badgeColor = is5Star ? _Palette.green : (ratingVal >= 3.8 ? _Palette.blue : (ratingVal >= 2.8 ? _Palette.amber : _Palette.red));

    return Container(
      margin: EdgeInsets.only(bottom: inGrid ? 0 : 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Palette.border),
        boxShadow: const [BoxShadow(color: Color(0x060F1B3D), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Beneficiary + Rating Pill + Timestamp
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar
              CircleAvatar(
                radius: 18,
                backgroundColor: _Palette.navy.withValues(alpha: 0.08),
                child: Text(
                  bName.isNotEmpty ? bName[0].toUpperCase() : 'B',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _Palette.navy),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            bName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: _Palette.navy),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(6)),
                          child: const Text('Verified Elder 👵', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: _Palette.blue)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(dateStr, style: const TextStyle(fontSize: 11, color: _Palette.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Rating Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_rounded, color: badgeColor, size: 16),
                    const SizedBox(width: 3),
                    Text(
                      ratingVal.toStringAsFixed(1),
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: badgeColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Feedback Quote Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _Palette.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _Palette.border.withValues(alpha: 0.5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.format_quote_rounded, color: _Palette.muted, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    feedback,
                    style: const TextStyle(fontSize: 13, color: _Palette.navy, height: 1.35, fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Bottom Meta: Field Executive (only if specific) & Hospital Hub Tag
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (hasSpecificExec)
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.badge_outlined, size: 14, color: _Palette.muted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          vName,
                          style: const TextStyle(fontSize: 11.5, color: _Palette.navy, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                )
              else
                const SizedBox.shrink(),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _Palette.violet.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.local_hospital_rounded, size: 12, color: _Palette.violet),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          hospital,
                          style: const TextStyle(fontSize: 11, color: _Palette.violet, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
