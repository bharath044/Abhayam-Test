import '../core/case_stream_builder.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../core/case_edit_store.dart';
import 'case_detail_screen.dart';
import 'other_service_actions.dart';

class _BenInfo {
  final String name;
  final String phone;
  final String age;
  final String bloodGroup;
  final String address;

  _BenInfo({
    required this.name,
    required this.phone,
    required this.age,
    required this.bloodGroup,
    required this.address,
  });
}

/// Dedicated Other Services management screen for Coordinator & Admin.
class OtherServicesTab extends StatefulWidget {
  final Profile? profile;
  final bool isCoordinator;

  const OtherServicesTab({
    super.key,
    this.profile,
    this.isCoordinator = true,
  });

  @override
  State<OtherServicesTab> createState() => _OtherServicesTabState();
}

class _OtherServicesTabState extends State<OtherServicesTab> {
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  String _statusFilter = 'all'; // 'all', 'active', 'closed'
  String _dateFilter = 'all'; // 'all', 'today', 'week'

  final Map<String, _BenInfo> _benCache = {};
  final Map<String, DateTime> _closedAtCache = {};

  Future<void> _fetchBenDetails(String benId, String notes) async {
    if (_benCache.containsKey(benId) && _benCache[benId]!.name.isNotEmpty && _benCache[benId]!.name != 'Beneficiary') return;

    if (notes.contains('⟦BEN|')) {
      final part = notes.split('⟦BEN|')[1].split('⟧')[0];
      final pieces = part.split('|');
      if (pieces.isNotEmpty && pieces[0].isNotEmpty) {
        final pClean = (pieces.length > 1 && pieces[1].isNotEmpty)
            ? pieces[1]
            : (benId.replaceAll(RegExp(r'\D'), '').length == 10 ? benId.replaceAll(RegExp(r'\D'), '') : '');
        _benCache[benId] = _BenInfo(
          name: pieces[0],
          phone: pClean,
          age: '65',
          bloodGroup: 'O+',
          address: 'Coimbatore',
        );
        if (mounted) setState(() {});
        return;
      }
    }

    try {
      Map<String, dynamic>? p;
      if (benId.length == 36 && benId.contains('-')) {
        p = await supa.from('profiles').select().eq('id', benId).maybeSingle();
      } else {
        p = await supa.from('profiles').select().eq('phone', benId).maybeSingle();
      }
      if (p != null) {
        final b = await supa.from('beneficiaries').select().eq('id', p['id'] ?? benId).maybeSingle();
        _benCache[benId] = _BenInfo(
          name: (p['full_name'] ?? 'Beneficiary').toString(),
          phone: (p['phone'] ?? benId).toString(),
          age: (b?['age'] ?? '—').toString(),
          bloodGroup: (b?['blood_group'] ?? '—').toString(),
          address: (p['address'] ?? '—').toString(),
        );
        if (mounted) setState(() {});
        return;
      }
    } catch (_) {}

    _benCache[benId] = _BenInfo(
      name: 'Beneficiary',
      phone: benId,
      age: '—',
      bloodGroup: '—',
      address: '—',
    );
    if (mounted) setState(() {});
  }

  Future<void> _closeServiceRequest(BuildContext context, SosCase c) async {
    final noteCtrl = TextEditingController(text: 'Elder care service assistance provided and completed.');
    final now = DateTime.now();
    final timeStr = DateFormat('dd MMM yyyy, hh:mm a').format(now);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFE7F8F1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Complete Service Request',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppColors.navy),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mark Case ${c.displayCaseNumber} as Completed / Closed?',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.navy),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFCCFBF1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.access_time_filled_rounded, size: 16, color: Color(0xFF0D9488)),
                  const SizedBox(width: 6),
                  Text(
                    'Completion Time: $timeStr',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF115E59)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Service Resolution Notes:',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textGrey),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Enter medicine delivery details, nursing remarks, or resolution notes...',
                hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF0D9488), width: 1.5)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            icon: const Icon(Icons.check, color: Colors.white, size: 18),
            label: const Text('Confirm Completed', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(dlgCtx, true),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _closedAtCache[c.id] = now;
      final fullNote = '${noteCtrl.text.trim()} [Closed: $timeStr]';
      await SosService.addUpdate(c.id, 'resolved', note: fullNote);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Service Request ${c.displayCaseNumber} marked as Completed at $timeStr'),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _dropServiceRequest(BuildContext context, SosCase c) async {
    final reasonCtrl = TextEditingController(text: 'Beneficiary unreachable / Service request dropped');
    final now = DateTime.now();
    final timeStr = DateFormat('dd MMM yyyy, hh:mm a').format(now);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.cancel_outlined, color: AppColors.red, size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Drop Service Request',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppColors.navy),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mark Case ${c.displayCaseNumber} as Dropped?',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.navy),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.access_time_filled_rounded, size: 16, color: AppColors.red),
                  const SizedBox(width: 6),
                  Text(
                    'Time: $timeStr',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.red),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Reason for Dropping:',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textGrey),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Enter reason (e.g. unreachable, cancelled by user)...',
                hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.red, width: 1.5)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Back', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.red,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            icon: const Icon(Icons.cancel_rounded, color: Colors.white, size: 18),
            label: const Text('Confirm Drop', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(dlgCtx, true),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _closedAtCache[c.id] = now;
      final fullNote = 'DROPPED: ${reasonCtrl.text.trim()} [Time: $timeStr]';
      await SosService.addUpdate(c.id, 'cancelled', note: fullNote);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Service Request ${c.displayCaseNumber} marked as Dropped'),
            backgroundColor: AppColors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _reopenServiceRequest(BuildContext context, SosCase c) async {
    final reasonCtrl = TextEditingController(text: 'Reopened by Coordinator for further assistance');
    final now = DateTime.now();
    final timeStr = DateFormat('dd MMM yyyy, hh:mm a').format(now);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.replay_rounded, color: Color(0xFF2563EB), size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Reopen Service Request',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: AppColors.navy),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reopen Case ${c.displayCaseNumber} back to active queue?',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.navy),
            ),
            const SizedBox(height: 12),
            const Text(
              'Reason for Reopening:',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textGrey),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Enter reason for reopening request...',
                hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.textGrey),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            icon: const Icon(Icons.replay_rounded, color: Colors.white, size: 18),
            label: const Text('Confirm Reopen', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(dlgCtx, true),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final reason = reasonCtrl.text.trim().isNotEmpty
          ? reasonCtrl.text.trim()
          : 'Reopened by Coordinator for further assistance';
      final stamp = DateFormat('dd/MM/yyyy hh:mm a').format(now);
      final newNotes = '${c.notes ?? ''}\n[Reopened on $stamp: $reason]'.trim();

      final saved = await CaseEditStore.save(c.id, {
        'status': 'triggered',
        'notes': newNotes,
      });
      SosService.publishSavedCase(SosCase.fromJson(saved));

      try {
        await SosService.addUpdate(
          c.id,
          'reopened',
          note: 'Request reopened by Coordinator: $reason',
          updateCaseStatus: false,
        );
      } catch (_) {}

      _closedAtCache.remove(c.id);
      Api.invalidateCache();
      await SosService.refreshLiveQueueNow();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Request ${c.displayCaseNumber} has been reopened and returned to active queue!'),
            backgroundColor: const Color(0xFF2563EB),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return CaseStreamBuilder(
      stream: SosService.liveQueueStream(),
      initialData: SosService.cachedLiveQueue,
      builder: (context, snapshot) {
        final allCases = snapshot.data ?? [];
        final otherCases = allCases.where((c) => c.isOther).toList();

        for (final c in otherCases) {
          _fetchBenDetails(c.beneficiaryId, c.notes ?? '');
        }

        final now = DateTime.now();
        final totalCount = otherCases.length;
        final droppedCount = otherCases.where((c) => c.status == 'cancelled' || c.status == 'dropped').length;
        final completedCount = otherCases.where((c) => c.status == 'resolved' || c.status == 'closed' || c.status == 'completed').length;
        final activeCount = totalCount - droppedCount - completedCount;
        final todayCount = otherCases.where((c) => c.triggeredAt.year == now.year && c.triggeredAt.month == now.month && c.triggeredAt.day == now.day).length;

        final filteredByStatus = otherCases.where((c) {
          final isDropped = c.status == 'cancelled' || c.status == 'dropped';
          final isCompleted = c.status == 'resolved' || c.status == 'closed' || c.status == 'completed';
          if (_statusFilter == 'active') return !isDropped && !isCompleted;
          if (_statusFilter == 'closed') return isCompleted;
          if (_statusFilter == 'dropped') return isDropped;
          return true;
        }).toList();

        final filteredByDate = filteredByStatus.where((c) {
          if (_dateFilter == 'today') {
            return c.triggeredAt.year == now.year &&
                   c.triggeredAt.month == now.month &&
                   c.triggeredAt.day == now.day;
          }
          if (_dateFilter == 'week') {
            final diff = now.difference(c.triggeredAt).inDays;
            return diff <= 7;
          }
          return true;
        }).toList();

        final finalCases = filteredByDate.where((c) {
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          final ben = _benCache[c.beneficiaryId];
          final name = (ben?.name ?? c.beneficiaryName).toLowerCase();
          final phone = (ben?.phone ?? c.beneficiaryPhone).toLowerCase();
          final caseNum = c.displayCaseNumber.toLowerCase();
          final notes = (c.notes ?? '').toLowerCase();
          final hosp = (c.hospitalName ?? '').toLowerCase();
          final hospRaw = (c.raw['hospital_name'] ?? c.raw['hospital'] ?? '').toString().toLowerCase();
          final staffName = (c.assignedStaffName ?? '').toLowerCase();
          final volName = (c.raw['volunteer_name'] ?? c.raw['assigned_exec_name'] ?? '').toString().toLowerCase();
          return name.contains(q) ||
              phone.contains(q) ||
              caseNum.contains(q) ||
              notes.contains(q) ||
              hosp.contains(q) ||
              hospRaw.contains(q) ||
              staffName.contains(q) ||
              volName.contains(q);
        }).toList();

        final isMobile = MediaQuery.of(context).size.width < 700;

        return Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          body: Column(
            children: [
              // ── 1. Top Header Hero Card ──
              Padding(
                padding: EdgeInsets.fromLTRB(isMobile ? 12 : 16, 12, isMobile ? 12 : 16, 10),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(isMobile ? 14 : 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.navy, Color(0xFF1E293B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.15),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isMobile) ...[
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
                              child: const Icon(Icons.medical_services_rounded, color: AppColors.gold, size: 22),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Other Services Hub',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Specialized elder care & custom requests ($totalCount total)',
                                    style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                                    maxLines: 2,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Mobile Row 2: Status & Date Dropdown Pills (Side-by-Side)
                        Row(
                          children: [
                            Expanded(
                              child: PopupMenuButton<String>(
                                onSelected: (val) => setState(() => _statusFilter = val),
                                itemBuilder: (ctx) => [
                                  _buildFilterMenuItem('all', 'All Status', _statusFilter == 'all', Icons.format_list_bulleted_rounded),
                                  _buildFilterMenuItem('active', 'Active Only', _statusFilter == 'active', Icons.pending_actions_rounded),
                                  _buildFilterMenuItem('closed', 'Completed Only', _statusFilter == 'closed', Icons.check_circle_outline_rounded),
                                  _buildFilterMenuItem('dropped', 'Dropped Only', _statusFilter == 'dropped', Icons.cancel_outlined),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.filter_list_rounded, size: 13, color: AppColors.gold),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          _statusFilter == 'all'
                                              ? 'Status: All'
                                              : (_statusFilter == 'active' ? 'Active' : (_statusFilter == 'closed' ? 'Completed' : 'Dropped')),
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down, color: Colors.white70),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: PopupMenuButton<String>(
                                onSelected: (val) => setState(() => _dateFilter = val),
                                itemBuilder: (ctx) => [
                                  _buildFilterMenuItem('all', 'All Dates', _dateFilter == 'all', Icons.all_inclusive_rounded),
                                  _buildFilterMenuItem('today', 'Today', _dateFilter == 'today', Icons.today_rounded),
                                  _buildFilterMenuItem('week', 'Past 7 Days', _dateFilter == 'week', Icons.date_range_rounded),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.gold),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          _dateFilter == 'all' ? 'Dates: All' : (_dateFilter == 'today' ? 'Today' : 'Past 7 Days'),
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(Icons.arrow_drop_down, color: Colors.white70),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Mobile Row 3: Horizontal Scrollable KPI Stat Pills
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _buildKpiHeroPill('Total', '$totalCount', Icons.assignment_outlined, const Color(0xFF60A5FA), 'all'),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _buildKpiHeroPill('Pending', '$activeCount', Icons.pending_actions_rounded, const Color(0xFFFBBF24), 'active'),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _buildKpiHeroPill('Completed', '$completedCount', Icons.check_circle_outline_rounded, const Color(0xFF4ADE80), 'closed'),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _buildKpiHeroPill('Dropped', '$droppedCount', Icons.cancel_outlined, const Color(0xFFF87171), 'dropped'),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _buildKpiHeroPill('Today', '$todayCount', Icons.today_rounded, const Color(0xFFA78BFA), 'today'),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        // Desktop / Tablet Layout: Side-by-Side
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.gold.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                                    ),
                                    child: const Icon(Icons.medical_services_rounded, color: AppColors.gold, size: 24),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Other Services Hub',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Specialized Elder Care Assistance & Custom Requests ($totalCount total)',
                                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Status Dropdown Pill
                                PopupMenuButton<String>(
                                  onSelected: (val) => setState(() => _statusFilter = val),
                                  itemBuilder: (ctx) => [
                                    _buildFilterMenuItem('all', 'All Status', _statusFilter == 'all', Icons.format_list_bulleted_rounded),
                                    _buildFilterMenuItem('active', 'Active Only', _statusFilter == 'active', Icons.pending_actions_rounded),
                                    _buildFilterMenuItem('closed', 'Completed Only', _statusFilter == 'closed', Icons.check_circle_outline_rounded),
                                    _buildFilterMenuItem('dropped', 'Dropped Only', _statusFilter == 'dropped', Icons.cancel_outlined),
                                  ],
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.filter_list_rounded, size: 13, color: AppColors.gold),
                                        const SizedBox(width: 5),
                                        Text(
                                          _statusFilter == 'all'
                                              ? 'Status'
                                              : (_statusFilter == 'active' ? 'Active' : (_statusFilter == 'closed' ? 'Completed' : 'Dropped')),
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                        const Icon(Icons.arrow_drop_down, color: Colors.white70),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                // Date Dropdown Pill
                                PopupMenuButton<String>(
                                  onSelected: (val) => setState(() => _dateFilter = val),
                                  itemBuilder: (ctx) => [
                                    _buildFilterMenuItem('all', 'All Dates', _dateFilter == 'all', Icons.all_inclusive_rounded),
                                    _buildFilterMenuItem('today', 'Today', _dateFilter == 'today', Icons.today_rounded),
                                    _buildFilterMenuItem('week', 'Past 7 Days', _dateFilter == 'week', Icons.date_range_rounded),
                                  ],
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.gold),
                                        const SizedBox(width: 5),
                                        Text(
                                          _dateFilter == 'all' ? 'All Dates' : (_dateFilter == 'today' ? 'Today' : 'Past 7 Days'),
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                        const Icon(Icons.arrow_drop_down, color: Colors.white70),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        // Quick Filter Stat Pills
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _buildKpiHeroPill('Total', '$totalCount', Icons.assignment_outlined, const Color(0xFF60A5FA), 'all'),
                            _buildKpiHeroPill('Pending', '$activeCount', Icons.pending_actions_rounded, const Color(0xFFFBBF24), 'active'),
                            _buildKpiHeroPill('Completed', '$completedCount', Icons.check_circle_outline_rounded, const Color(0xFF4ADE80), 'closed'),
                            _buildKpiHeroPill('Dropped', '$droppedCount', Icons.cancel_outlined, const Color(0xFFF87171), 'dropped'),
                            _buildKpiHeroPill('Today', '$todayCount', Icons.today_rounded, const Color(0xFFA78BFA), 'today'),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // ── 2. Prominent Search Box at Top ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: const [
                      BoxShadow(color: Color(0x06000000), blurRadius: 8, offset: Offset(0, 2)),
                    ],
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search by beneficiary, phone, or requirement...',
                      hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.navy, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.cancel_rounded, color: Colors.grey, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade200)),
                      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: BorderSide(color: AppColors.navy, width: 1.5)),
                    ),
                  ),
                ),
              ),

              // ── LIST OF OTHER SERVICE REQUESTS ──
              Expanded(
                child: finalCases.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: const BoxDecoration(
                                color: Color(0xFFCCFBF1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.medical_services_outlined, size: 36, color: Color(0xFF0D9488)),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'No Service Requests Found',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.navy),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Other service requests raised by senior citizens will appear here.',
                              style: TextStyle(fontSize: 12, color: AppColors.textGrey),
                            ),
                          ],
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final isTwoCol = constraints.maxWidth >= 720;
                          if (isTwoCol) {
                            return GridView.builder(
                              padding: const EdgeInsets.all(14),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                mainAxisExtent: 260,
                              ),
                              itemCount: finalCases.length,
                              itemBuilder: (context, idx) => _buildServiceCard(context, finalCases[idx]),
                            );
                          } else {
                            return ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: finalCases.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, idx) => _buildServiceCard(context, finalCases[idx]),
                            );
                          }
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildServiceCard(BuildContext context, SosCase c) {
    final ben = _benCache[c.beneficiaryId];
    final isDropped = c.status == 'cancelled' || c.status == 'dropped';
    final isCompleted = c.status == 'resolved' || c.status == 'closed' || c.status == 'completed';
    final isClosed = isDropped || isCompleted;
    final requirement = c.serviceProblem.isNotEmpty ? c.serviceProblem : 'Elder Care & General Assistance';
    final rawCardPhone = (ben?.phone ?? c.beneficiaryPhone).trim();
    final bool hasCardMobile = rawCardPhone.isNotEmpty &&
        rawCardPhone != '9999999999' &&
        rawCardPhone != '—' &&
        !rawCardPhone.toUpperCase().startsWith('BEN-') &&
        rawCardPhone.replaceAll(RegExp(r'\D'), '').length >= 10;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showDetailSheet(context, c),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isClosed ? const Color(0xFFE2E8F0) : const Color(0xFF0D9488).withOpacity(0.35),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: isClosed ? Colors.black.withOpacity(0.02) : const Color(0xFF0D9488).withOpacity(0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InitialsAvatar(
                      name: ben?.name ?? c.beneficiaryName,
                      radius: 20,
                      bg: const Color(0xFFCCFBF1),
                      fg: const Color(0xFF0D9488),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                c.displayCaseNumber,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: Color(0xFF0D9488),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: const Text(
                                  'Others',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                DateFormat('dd MMM · hh:mm a').format(c.triggeredAt),
                                style: const TextStyle(fontSize: 10.5, color: AppColors.textGrey),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ben?.name ?? c.beneficiaryName,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (hasCardMobile)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.phone_rounded, size: 12, color: AppColors.textGrey),
                                    const SizedBox(width: 3),
                                    Text(
                                      rawCardPhone,
                                      style: const TextStyle(fontSize: 11, color: AppColors.navy, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: const Color(0xFFFDE68A), width: 0.8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.phone_disabled_rounded, size: 10, color: Color(0xFFB45309)),
                                      SizedBox(width: 3),
                                      Text('No Mobile', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                                    ],
                                  ),
                                ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.location_on_rounded, size: 12, color: AppColors.textGrey),
                                  const SizedBox(width: 3),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 160),
                                    child: Text(
                                      ben?.address ?? 'Coimbatore',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textGrey),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Requirement Box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDFA),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF99F6E4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.edit_note_rounded, color: Color(0xFF0D9488), size: 17),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          requirement,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Row 1: Status Chip & Contact Call Button
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDropped
                            ? const Color(0xFFFEE2E2)
                            : (isCompleted ? const Color(0xFFE7F8F1) : const Color(0xFFFEF3C7)),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDropped
                                ? Icons.cancel_rounded
                                : (isCompleted ? Icons.check_circle_rounded : Icons.pending_actions_rounded),
                            size: 13,
                            color: isDropped
                                ? AppColors.red
                                : (isCompleted ? const Color(0xFF10B981) : const Color(0xFFD97706)),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isDropped
                                ? 'Dropped'
                                : (isCompleted ? 'Completed' : 'Pending Action'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: isDropped
                                  ? const Color(0xFFB91C1C)
                                  : (isCompleted ? const Color(0xFF047857) : const Color(0xFFB45309)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (hasCardMobile)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.green,
                          side: const BorderSide(color: AppColors.green, width: 1.2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          minimumSize: const Size(0, 34),
                        ),
                        icon: const Icon(Icons.phone_rounded, size: 14),
                        label: const Text('Call', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        onPressed: () => launchUrl(Uri.parse('tel:$rawCardPhone')),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                // Row 2: Action Buttons
                if (!isClosed)
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.navy,
                            side: const BorderSide(color: AppColors.navy, width: 1.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                            minimumSize: const Size(0, 40),
                          ),
                          icon: const Icon(Icons.description_outlined, size: 15),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('View / Update', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 3,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.red,
                            side: const BorderSide(color: AppColors.red, width: 1.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                            minimumSize: const Size(0, 40),
                          ),
                          icon: const Icon(Icons.cancel_outlined, size: 15),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Drop', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                          ),
                          onPressed: () => _dropServiceRequest(context, c),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 4,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488),
                            foregroundColor: Colors.white,
                            elevation: 0.5,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                            minimumSize: const Size(0, 40),
                          ),
                          icon: const Icon(Icons.check_rounded, color: Colors.white, size: 15),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Complete', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white)),
                          ),
                          onPressed: () => _closeServiceRequest(context, c),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.navy,
                            side: const BorderSide(color: AppColors.navy, width: 1.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                            minimumSize: const Size(0, 40),
                          ),
                          icon: const Icon(Icons.visibility_outlined, size: 15),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('View Details', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0.5,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                            minimumSize: const Size(0, 40),
                          ),
                          icon: const Icon(Icons.replay_rounded, color: Colors.white, size: 15),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Reopen', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Colors.white)),
                          ),
                          onPressed: () => _reopenServiceRequest(context, c),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetailSheet(BuildContext context, SosCase c) {
    final ben = _benCache[c.beneficiaryId];
    final isClosed = c.status == 'resolved' || c.status == 'closed' || c.status == 'cancelled';
    final requirement = c.serviceProblem.isNotEmpty ? c.serviceProblem : 'Elder Care & General Assistance';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        minChildSize: 0.35,
        builder: (_, sc) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: ListView(
            controller: sc,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  InitialsAvatar(name: ben?.name ?? 'Bharath', radius: 26, bg: const Color(0xFFCCFBF1), fg: const Color(0xFF0D9488)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ben?.name ?? 'Bharath', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.navy)),
                        Text(c.displayCaseNumber, style: const TextStyle(fontSize: 12.5, color: Color(0xFF0D9488), fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isClosed ? const Color(0xFFE7F8F1) : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isClosed ? 'Completed' : 'Pending',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isClosed ? const Color(0xFF047857) : const Color(0xFFB45309)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              () {
                final rawDetailPhone = (ben?.phone ?? c.beneficiaryPhone).trim();
                final bool hasDetailMobile = rawDetailPhone.isNotEmpty &&
                    rawDetailPhone != '9999999999' &&
                    rawDetailPhone != '—' &&
                    !rawDetailPhone.toUpperCase().startsWith('BEN-') &&
                    rawDetailPhone.replaceAll(RegExp(r'\D'), '').length >= 10;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _detailRow(
                      hasDetailMobile ? Icons.phone_rounded : Icons.phone_disabled_rounded,
                      'Phone',
                      hasDetailMobile ? rawDetailPhone : 'No Mobile Number',
                      hasDetailMobile ? AppColors.green : const Color(0xFFB45309),
                    ),
                    _detailRow(Icons.location_on_rounded, 'Address', ben?.address ?? 'Coimbatore', AppColors.navy),
                    _detailRow(Icons.bloodtype_rounded, 'Blood Group', ben?.bloodGroup ?? 'O+', Colors.red),
                    _detailRow(Icons.calendar_today_rounded, 'Requested', DateFormat('dd MMM yyyy, hh:mm a').format(c.triggeredAt), AppColors.textGrey),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF86EFAC))),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(children: [
                            Icon(Icons.medical_services_rounded, color: Color(0xFF0D9488), size: 16),
                            SizedBox(width: 6),
                            Text('Service Requirement', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                          ]),
                          const SizedBox(height: 6),
                          Text(requirement, style: const TextStyle(fontSize: 13, color: AppColors.navy, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    OtherServiceActions(
                      isClosed: isClosed,
                      isAssigned: c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty,
                      onCall: hasDetailMobile ? () => launchUrl(Uri.parse('tel:$rawDetailPhone')) : null,
                      onAssign: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
                        );
                      },
                      onDrop: () {
                        Navigator.pop(ctx);
                        _dropServiceRequest(context, c);
                      },
                      onComplete: () {
                        Navigator.pop(ctx);
                        _closeServiceRequest(context, c);
                      },
                      onReopen: () {
                        Navigator.pop(ctx);
                        _reopenServiceRequest(context, c);
                      },
                    ),
                  ],
                );
              }(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 10),
        Text('$label: ', style: const TextStyle(fontSize: 12.5, color: AppColors.textGrey, fontWeight: FontWeight.w600)),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5, color: AppColors.navy, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis)),
      ],
    ),
  );


  Widget _buildKpiHeroPill(String label, String count, IconData icon, Color color, String filterId) {
    final isSelected = filterId == 'today' ? _dateFilter == 'today' : _statusFilter == filterId;
    return InkWell(
      onTap: () {
        if (filterId == 'today') {
          setState(() {
            _dateFilter = _dateFilter == 'today' ? 'all' : 'today';
          });
        } else {
          setState(() {
            _statusFilter = filterId;
          });
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : color.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? Colors.white : color.withValues(alpha: 0.35),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: isSelected ? AppColors.navy : color),
            const SizedBox(width: 5),
            Text(
              '$label: $count',
              style: TextStyle(
                color: isSelected ? AppColors.navy : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiBadge(String label, String count, Color color, IconData icon) {
    return Container(
      constraints: const BoxConstraints(minWidth: 95),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                count,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: color,
                  height: 1.1,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textGrey,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildFilterMenuItem(String value, String title, bool isSelected, IconData icon) {
    return PopupMenuItem<String>(
      value: value,
      height: 40,
      child: Row(
        children: [
          Icon(icon, size: 16, color: isSelected ? AppColors.navy : AppColors.textGrey),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                color: isSelected ? AppColors.navy : const Color(0xFF334155),
              ),
            ),
          ),
          if (isSelected) const Icon(Icons.check_rounded, size: 16, color: AppColors.navy),
        ],
      ),
    );
  }
}
