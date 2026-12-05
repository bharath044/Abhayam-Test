import '../core/async_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

class _AdminPalette {
  static const Color navy = Color(0xFF0F172A);
  static const Color blue = Color(0xFF2563EB);
  static const Color bg = Color(0xFFF8FAFC);
  static const Color border = Color(0xFFE2E8F0);
  static const Color text = Color(0xFF1E293B);
  static const Color muted = Color(0xFF64748B);
}

class TeleConsultationTab extends StatelessWidget {
  final Profile? profile;
  final bool isCoordinator;
  const TeleConsultationTab({super.key, this.profile, this.isCoordinator = false});

  @override
  Widget build(BuildContext context) {
    final prof = profile ?? Profile(id: 'admin', fullName: 'Dr. J S Bhuvaneswaran', role: 'admin');
    return TeleConsultationAdminScreen(profile: prof);
  }
}

class TeleConsultationAdminScreen extends StatefulWidget {
  final Profile profile;
  const TeleConsultationAdminScreen({super.key, required this.profile});

  @override
  State<TeleConsultationAdminScreen> createState() => _TeleConsultationAdminScreenState();
}

class _TeleConsultationAdminScreenState extends State<TeleConsultationAdminScreen> {
  bool _loading = true;
  List<TeleConsultation> _appointments = [];
  String _activeTab = 'requests'; // 'requests' or 'slots_manager'
  String _requestSearch = '';
  String _requestStatusFilter = 'all';

  // Slot Manager State (Admin Doctor)
  DateTime _slotSelectedDate = DateTime.now();
  List<Map<String, dynamic>> _doctorSlots = [];
  bool _loadingSlots = false;

  String get _doctorDocId => 'doc_bhuvaneswaran';
  String get _doctorDocName => 'Dr. J S Bhuvaneswaran';

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadDoctorSlots();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final String? benId = (widget.profile.role == 'beneficiary') ? widget.profile.id : null;
    final String? docId = (widget.profile.role == 'doctor') ? widget.profile.id : null;
    final results = await TeleConsultationService.fetchAppointments(
      beneficiaryId: benId,
      doctorId: docId,
    );

    if (mounted) {
      final profPhone = (widget.profile.phone ?? '').replaceAll(RegExp(r'\D'), '');
      final filtered = results.where((tc) {
        if (widget.profile.role != 'beneficiary') return true;
        final tcPhone = tc.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
        return tc.beneficiaryId == widget.profile.id || (profPhone.isNotEmpty && tcPhone.isNotEmpty && (tcPhone == profPhone || tcPhone.endsWith(profPhone) || profPhone.endsWith(tcPhone)));
      }).toList();

      setState(() {
        _appointments = filtered;
        _loading = false;
      });
    }
  }

  Future<void> _loadDoctorSlots({bool showLoadingIndicator = false}) async {
    if (showLoadingIndicator && _doctorSlots.isEmpty) {
      setState(() => _loadingSlots = true);
    }
    final dateStr = DateFormat('yyyy-MM-dd').format(_slotSelectedDate);
    final slots = await TeleConsultationService.getSlots(
      doctorId: _doctorDocId,
      date: dateStr,
    );

    if (mounted) {
      setState(() {
        _doctorSlots = slots;
        _loadingSlots = false;
      });
    }
  }

  Future<void> _toggleSlot(String slotTime) async {
    // 1. Instant optimistic UI update so the slot state changes immediately without scroll jump
    setState(() {
      for (final s in _doctorSlots) {
        if (s['slot_time'] == slotTime) {
          final isAvail = s['is_available'] == true;
          s['is_available'] = !isAvail;
          s['is_blocked'] = isAvail;
          break;
        }
      }
    });

    final dateStr = DateFormat('yyyy-MM-dd').format(_slotSelectedDate);
    final ok = await TeleConsultationService.toggleSlotAvailability(
      doctorId: _doctorDocId,
      date: dateStr,
      slotTime: slotTime,
    );

    if (!ok) {
      // Revert if API failed
      await _loadDoctorSlots(showLoadingIndicator: false);
    }
  }

  Future<void> _bulkSetSlots(String action, String label) async {
    final dateStr = DateFormat('yyyy-MM-dd').format(_slotSelectedDate);
    await TeleConsultationService.bulkSetSlots(
      doctorId: _doctorDocId,
      date: dateStr,
      action: action,
    );
    await _loadDoctorSlots(showLoadingIndicator: false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ $label applied for ${DateFormat("d MMM yyyy").format(_slotSelectedDate)}'),
          backgroundColor: const Color(0xFF16A34A),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openMeetLink(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open meet link: $url')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _AdminPalette.bg,
      child: _loading && _appointments.isEmpty
          ? const Center(child: AppProgressIndicator(color: _AdminPalette.blue))
          : RefreshIndicator(
              onRefresh: () async {
                await _loadData();
                await _loadDoctorSlots();
              },
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                children: [
                  _buildHeaderNav(),
                  const SizedBox(height: 16),
                  if (_activeTab == 'requests')
                    _buildRequestsView()
                  else
                    _buildDoctorSlotsManagerView(),
                ],
              ),
            ),
    );
  }

  Widget _buildHeaderNav() {
    final pendingCount = _appointments.where((a) => a.isPending).length;
    final scheduledCount = _appointments.where((a) => a.isScheduled).length;
    final completedCount = _appointments.where((a) => a.isCompleted).length;
    final cancelledCount = _appointments.where((a) => a.status.toLowerCase() == 'cancelled').length;
    final isMobile = MediaQuery.of(context).size.width < 700;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isMobile ? 14 : 20),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(isMobile ? 9 : 10),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                      ),
                      child: Icon(Icons.video_call_rounded, color: AppColors.gold, size: isMobile ? 22 : 24),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Teleconsultation Care Center',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: isMobile ? 17 : 18,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Doctor consultations, appointments & slot management (${_appointments.length} total)',
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Refresh data',
                icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 21),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () async {
                  await _loadData();
                  await _loadDoctorSlots();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Sub-Tab Switcher (Requests vs Doctor Slots)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _heroTabPill('requests', 'Teleconsultation Requests', _appointments.length, Icons.video_call_rounded),
                const SizedBox(width: 8),
                _heroTabPill('slots_manager', 'Doctor Availability & 30-Min Slots 🩺', _doctorSlots.where((s) => s['is_available'] == true).length, Icons.edit_calendar_rounded),
              ],
            ),
          ),
          if (_activeTab == 'requests') ...[
            const SizedBox(height: 12),
            if (isMobile)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _heroFilterPill('all', 'All', '${_appointments.length}', Icons.grid_view_rounded, const Color(0xFF60A5FA)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _heroFilterPill('pending', 'Pending', '$pendingCount', Icons.hourglass_top_rounded, const Color(0xFFFBBF24)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _heroFilterPill('scheduled', 'Scheduled', '$scheduledCount', Icons.event_available_rounded, const Color(0xFF4ADE80)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _heroFilterPill('completed', 'Completed', '$completedCount', Icons.check_circle_rounded, const Color(0xFF38BDF8)),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _heroFilterPill('cancelled', 'Cancelled', '$cancelledCount', Icons.cancel_outlined, const Color(0xFFF87171)),
                    ),
                  ],
                ),
              )
            else
              // Clickable status filter pills (desktop wrap)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _heroFilterPill('all', 'All', '${_appointments.length}', Icons.grid_view_rounded, const Color(0xFF60A5FA)),
                  _heroFilterPill('pending', 'Pending', '$pendingCount', Icons.hourglass_top_rounded, const Color(0xFFFBBF24)),
                  _heroFilterPill('scheduled', 'Scheduled', '$scheduledCount', Icons.event_available_rounded, const Color(0xFF4ADE80)),
                  _heroFilterPill('completed', 'Completed', '$completedCount', Icons.check_circle_rounded, const Color(0xFF38BDF8)),
                  _heroFilterPill('cancelled', 'Cancelled', '$cancelledCount', Icons.cancel_outlined, const Color(0xFFF87171)),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _heroTabPill(String key, String label, int count, IconData icon) {
    final isSel = _activeTab == key;
    return InkWell(
      onTap: () {
        setState(() => _activeTab = key);
        if (key == 'slots_manager') _loadDoctorSlots();
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSel ? Colors.white : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSel ? Colors.white : Colors.white.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: isSel ? AppColors.navy : Colors.white),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: isSel ? AppColors.navy : Colors.white,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isSel ? AppColors.navy.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isSel ? AppColors.navy : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroFilterPill(String filterKey, String label, String count, IconData icon, Color color) {
    final isSel = _requestStatusFilter == filterKey;
    return InkWell(
      onTap: () => setState(() => _requestStatusFilter = filterKey),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSel ? Colors.white : color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSel ? Colors.white : color.withValues(alpha: 0.35),
            width: isSel ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: isSel ? AppColors.navy : color),
            const SizedBox(width: 5),
            Text(
              '$label: $count',
              style: TextStyle(
                color: isSel ? AppColors.navy : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestsView() {
    final filtered = _appointments.where((a) {
      if (_requestStatusFilter == 'pending' && !a.isPending) return false;
      if (_requestStatusFilter == 'scheduled' && !a.isScheduled) return false;
      if (_requestStatusFilter == 'completed' && !a.isCompleted) return false;
      if (_requestStatusFilter == 'cancelled' && a.status.toLowerCase() != 'cancelled') return false;

      if (_requestSearch.isNotEmpty) {
        final q = _requestSearch.toLowerCase();
        final matchNum = a.appointmentNumber.toLowerCase().contains(q);
        final matchBen = a.beneficiaryName.toLowerCase().contains(q);
        final matchDoc = (a.doctorName ?? '').toLowerCase().contains(q);
        final matchReason = (a.reason ?? '').toLowerCase().contains(q);
        if (!matchNum && !matchBen && !matchDoc && !matchReason) return false;
      }
      return true;
    }).toList();

    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    final isMobile = width < 700;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Prominent Search Box at Top ──
        Container(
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
            onChanged: (v) => setState(() => _requestSearch = v.trim()),
            decoration: InputDecoration(
              hintText: isMobile
                  ? 'Search requests, patient, doctor...'
                  : 'Search by Appointment ID, Patient Name, Doctor, or Symptoms...',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.navy, size: 20),
              suffixIcon: _requestSearch.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.cancel_rounded, color: Colors.grey, size: 18),
                      onPressed: () => setState(() => _requestSearch = ''),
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
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search_off_rounded, size: 48, color: Colors.grey.shade400),
                  const SizedBox(height: 10),
                  Text(
                    _requestSearch.isNotEmpty
                        ? 'No teleconsultations match "$_requestSearch"'
                        : 'No teleconsultation requests found',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                    textAlign: TextAlign.center,
                  ),
                  if (_requestSearch.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    TextButton.icon(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      label: const Text('Clear Search Filter'),
                      onPressed: () => setState(() => _requestSearch = ''),
                    ),
                  ],
                ],
              ),
            ),
          )
        else if (isDesktop)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 260,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, i) => _buildRequestCard(filtered[i]),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _buildRequestCard(filtered[i]),
          ),
      ],
    );
  }

  Widget _kpiTile({
    required String filterKey,
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    final isSelected = _requestStatusFilter == filterKey;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() {
            _requestStatusFilter = isSelected ? 'all' : filterKey;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? color.withOpacity(0.08) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color : _AdminPalette.border,
              width: isSelected ? 1.6 : 1.0,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: color, size: 17),
                  const SizedBox(width: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isSelected ? color : _AdminPalette.text,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterButton(String filterKey, String label, Color activeColor) {
    final active = _requestStatusFilter == filterKey;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _requestStatusFilter = filterKey),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? activeColor : _AdminPalette.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : _AdminPalette.text,
            fontWeight: active ? FontWeight.bold : FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildRequestCard(TeleConsultation appt) {
    Color badgeColor;
    String badgeText;
    IconData badgeIcon;

    if (appt.isPending) {
      badgeColor = const Color(0xFFD97706);
      badgeText = 'PENDING ASSIGNMENT';
      badgeIcon = Icons.hourglass_top_rounded;
    } else if (appt.isScheduled) {
      badgeColor = const Color(0xFF16A34A);
      badgeText = 'SCHEDULED';
      badgeIcon = Icons.event_available_rounded;
    } else if (appt.status.toLowerCase() == 'cancelled') {
      badgeColor = AppColors.red;
      badgeText = 'CANCELLED';
      badgeIcon = Icons.cancel_rounded;
    } else {
      badgeColor = const Color(0xFF2563EB);
      badgeText = appt.status.toUpperCase();
      badgeIcon = Icons.check_circle_outline_rounded;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _showFullDetailModal(appt),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _AdminPalette.border),
          boxShadow: const [BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: const Color(0xFF0F766E).withOpacity(0.12),
                      child: Text(
                        appt.beneficiaryName.isNotEmpty ? appt.beneficiaryName[0].toUpperCase() : 'P',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F766E), fontSize: 14),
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
                                  appt.beneficiaryName,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: _AdminPalette.navy),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '(${appt.appointmentNumber})',
                                style: const TextStyle(fontSize: 11, color: _AdminPalette.muted, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            [
                              if (appt.beneficiaryPhone.isNotEmpty) appt.beneficiaryPhone,
                              if (appt.beneficiaryAge != null) '${appt.beneficiaryAge} yrs',
                              if (appt.beneficiaryBloodGroup != null) appt.beneficiaryBloodGroup!,
                            ].join(' · '),
                            style: const TextStyle(fontSize: 11.5, color: _AdminPalette.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badgeIcon, size: 11, color: badgeColor),
                          const SizedBox(width: 3),
                          Text(badgeText, style: TextStyle(color: badgeColor, fontWeight: FontWeight.bold, fontSize: 9.5)),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 14),

                if (appt.reason != null && appt.reason!.isNotEmpty) ...[
                  Text(
                    'Complaint: ${appt.reason}',
                    style: const TextStyle(fontSize: 12, color: _AdminPalette.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                ],
                if (appt.preferredSlot != null && appt.preferredSlot!.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(Icons.access_time, size: 12, color: Color(0xFF0F766E)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Slot: ${appt.preferredSlot}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0F766E)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],

                if (appt.isScheduled) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_user_rounded, color: Color(0xFF16A34A), size: 15),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${appt.doctorName} · ${appt.appointmentDate ?? ""} (${appt.slotTime ?? ""})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF15803D)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (appt.status.toLowerCase() == 'cancelled') ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cancel_rounded, size: 13, color: AppColors.red),
                        SizedBox(width: 4),
                        Text('Appointment Cancelled', style: TextStyle(fontSize: 11, color: AppColors.red, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ],
            ),

            // Action Buttons Row (Always Visible at bottom of card!)
            Row(
              children: [
                if (appt.isPending) ...[
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      icon: const Icon(Icons.assignment_ind_rounded, size: 16),
                      label: const Text('Assign Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => _showFullDetailModal(appt),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      foregroundColor: AppColors.red,
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    ),
                    child: const Text('Cancel', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    onPressed: () => _cancelConsultation(appt),
                  ),
                ] else if (appt.isScheduled) ...[
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      icon: const Icon(Icons.video_call_rounded, size: 16),
                      label: const Text('Join Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => _openMeetLink(appt.meetLink),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      foregroundColor: const Color(0xFF0F766E),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                    ),
                    child: const Text('Reschedule', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: () => _showFullDetailModal(appt, startInRescheduleMode: true),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Cancel Meeting',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFFEE2E2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 16, color: AppColors.red),
                    onPressed: () => _cancelConsultation(appt),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Complete',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFDCFCE7),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
                    onPressed: () => _markCompleted(appt),
                  ),
                ] else if (appt.status.toLowerCase() == 'cancelled') ...[
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 15),
                      label: const Text('Re-Assign Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => _showFullDetailModal(appt),
                    ),
                  ),
                ] else ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        foregroundColor: _AdminPalette.navy,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('View Full Details', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                      onPressed: () => _showFullDetailModal(appt),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDoctorSlotsManagerView() {
    final availableCount = _doctorSlots.where((s) => s['is_available'] == true).length;
    final blockedCount = _doctorSlots.where((s) => s['is_blocked'] == true).length;
    final bookedCount = _doctorSlots.where((s) => s['is_booked'] == true).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 24,
                backgroundColor: Color(0xFF0F766E),
                child: Icon(Icons.medical_services_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          _doctorDocName,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16A34A).withOpacity(0.25),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('ADMIN & SPECIALIST DOCTOR', style: TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.bold, fontSize: 10)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'PSG Hospitals, Coimbatore · Click any slot to toggle Available / Unavailable for Medical Coordinators to book.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _AdminPalette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_month_rounded, color: Color(0xFF0F766E), size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Select Date: ${DateFormat("EEEE, d MMMM yyyy").format(_slotSelectedDate)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: _AdminPalette.navy),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      backgroundColor: const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.date_range_rounded, size: 16),
                    label: const Text('Pick Other Date', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _slotSelectedDate,
                        firstDate: DateTime.now().subtract(const Duration(days: 1)),
                        lastDate: DateTime.now().add(const Duration(days: 60)),
                      );
                      if (picked != null) {
                        setState(() => _slotSelectedDate = picked);
                        _loadDoctorSlots();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),

              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(7, (i) {
                    final d = DateTime.now().add(Duration(days: i));
                    final isSel = DateFormat('yyyy-MM-dd').format(d) == DateFormat('yyyy-MM-dd').format(_slotSelectedDate);
                    final label = (i == 0) ? 'Today (${DateFormat("d MMM").format(d)})' : (i == 1 ? 'Tomorrow (${DateFormat("d MMM").format(d)})' : DateFormat('EEE, d MMM').format(d));

                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          setState(() => _slotSelectedDate = d);
                          _loadDoctorSlots();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: isSel ? _AdminPalette.navy : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isSel ? _AdminPalette.navy : const Color(0xFFCBD5E1)),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: isSel ? Colors.white : _AdminPalette.text,
                              fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _AdminPalette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Quick Actions:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _AdminPalette.navy)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    height: 42,
                    width: (MediaQuery.sizeOf(context).width < 500) ? double.infinity : 220,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 1,
                      ),
                      icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Mark All Available', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                      ),
                      onPressed: () => _bulkSetSlots('all_available', 'All Slots Available'),
                    ),
                  ),
                  SizedBox(
                    height: 42,
                    width: (MediaQuery.sizeOf(context).width < 500) ? double.infinity : 220,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        foregroundColor: AppColors.red,
                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.block_rounded, size: 17),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Mark All Unavailable', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                      ),
                      onPressed: () => _bulkSetSlots('all_blocked', 'All Slots Unavailable'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _slotCountChip('Available Slots', '$availableCount', const Color(0xFF16A34A)),
            _slotCountChip('Unavailable / Blocked', '$blockedCount', AppColors.red),
            _slotCountChip('Booked by Patients', '$bookedCount', const Color(0xFF2563EB)),
          ],
        ),
        const SizedBox(height: 14),

        if (_loadingSlots && _doctorSlots.isEmpty)
          const Center(child: Padding(padding: EdgeInsets.all(40), child: AppProgressIndicator()))
        else if (_doctorSlots.isEmpty)
          Container(
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: const Center(child: Text('No slots generated. Click "Mark All Available" to generate slots.')),
          )
        else
          Opacity(
            opacity: _loadingSlots ? 0.6 : 1.0,
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 270,
                mainAxisExtent: 100,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: _doctorSlots.length,
              itemBuilder: (context, i) {
                final slot = _doctorSlots[i];
                final slotLabel = slot['slot_time'] as String;
                final isAvail = slot['is_available'] == true;
                final isBlocked = slot['is_blocked'] == true;
                final isBooked = slot['is_booked'] == true;
                final isPassed = slot['is_passed'] == true;
                final patient = slot['patient_name'] as String?;

                Color cardBg;
                Color borderCol;
                Color textCol;
                String statusText;
                IconData statusIcon;

                if (isBooked) {
                  cardBg = const Color(0xFFEFF6FF);
                  borderCol = const Color(0xFFBFDBFE);
                  textCol = const Color(0xFF1D4ED8);
                  statusText = 'BOOKED: ${patient ?? "Patient"}';
                  statusIcon = Icons.verified_rounded;
                } else if (isAvail) {
                  cardBg = const Color(0xFFF0FDF4);
                  borderCol = const Color(0xFF86EFAC);
                  textCol = const Color(0xFF15803D);
                  statusText = isPassed ? 'AVAILABLE (Passed)' : 'AVAILABLE (Tap to Block)';
                  statusIcon = Icons.check_circle_rounded;
                } else {
                  cardBg = const Color(0xFFFEF2F2);
                  borderCol = const Color(0xFFFECACA);
                  textCol = AppColors.red;
                  statusText = isPassed ? 'UNAVAILABLE (Passed)' : 'UNAVAILABLE (Tap to Enable)';
                  statusIcon = Icons.block_rounded;
                }

                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (isBooked) {
                      final dateStr = DateFormat('yyyy-MM-dd').format(_slotSelectedDate);
                      final match = _appointments.firstWhere(
                        (a) => a.appointmentDate == dateStr && a.slotTime == slotLabel && a.isScheduled,
                        orElse: () => _appointments.firstWhere(
                          (a) => a.slotTime == slotLabel || (patient != null && a.beneficiaryName.toLowerCase().contains(patient.toLowerCase())),
                          orElse: () => TeleConsultation(
                            id: 'booked_$slotLabel',
                            appointmentNumber: 'TC-BOOKED',
                            beneficiaryId: '',
                            beneficiaryName: patient ?? 'Patient',
                            beneficiaryPhone: '',
                            doctorId: _doctorDocId,
                            doctorName: _doctorDocName,
                            status: 'scheduled',
                            appointmentDate: dateStr,
                            slotTime: slotLabel,
                            createdAt: DateTime.now(),
                          ),
                        ),
                      );
                      _showFullDetailModal(match);
                    } else {
                      _toggleSlot(slotLabel);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderCol, width: 1.2),
                      boxShadow: const [BoxShadow(color: Color(0x04000000), blurRadius: 4, offset: Offset(0, 2))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.access_time_rounded, size: 14, color: textCol),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                slotLabel,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: _AdminPalette.navy,
                                  decoration: isBlocked ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Icon(statusIcon, size: 13, color: textCol),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                statusText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: textCol,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _slotCountChip(String label, String count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _AdminPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text('$count $label', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5, color: _AdminPalette.navy)),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // 3. FULL DETAIL MODAL WITH DIRECT IN-PLACE TIME SLOT ASSIGNMENT!
  // ════════════════════════════════════════════════════════════════════════════
  void _showFullDetailModal(TeleConsultation tc, {bool startInRescheduleMode = false}) {
    DateTime selectedDate = tc.appointmentDate != null ? DateTime.tryParse(tc.appointmentDate!) ?? DateTime.now() : DateTime.now();
    final todayFloor = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    if (selectedDate.isBefore(todayFloor)) {
      selectedDate = todayFloor;
    }
    String? selectedSlot = tc.slotTime;
    bool isRescheduling = tc.isPending || startInRescheduleMode;
    bool loadingSlots = isRescheduling;
    List<Map<String, dynamic>> availableSlots = [];
    bool hasInitiatedFetch = false;
    final meetLinkCtrl = TextEditingController(
      text: tc.meetLink.isNotEmpty && !tc.meetLink.contains('jit.si') ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz',
    );

    final modalScrollCtrl = ScrollController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          List<Map<String, dynamic>> getBookableSlots() {
            final now = DateTime.now();
            final isToday = selectedDate.year == now.year && selectedDate.month == now.month && selectedDate.day == now.day;
            return availableSlots.where((s) {
              if (s['is_available'] != true) return false;
              if (isToday) {
                final startTimeStr = s['start_time'] as String?;
                if (startTimeStr != null && startTimeStr.contains(':')) {
                  final parts = startTimeStr.split(':');
                  final h = int.tryParse(parts[0]) ?? 0;
                  final m = int.tryParse(parts[1]) ?? 0;
                  final slotDt = DateTime(now.year, now.month, now.day, h, m);
                  if (slotDt.isBefore(now.add(const Duration(minutes: 5)))) return false;
                }
              }
              return true;
            }).toList();
          }

          Future<void> fetchDocSlots() async {
            if (!ctx.mounted) return;
            setModalState(() => loadingSlots = true);
            final dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);
            final slots = await TeleConsultationService.getSlots(doctorId: _doctorDocId, date: dateStr);
            if (ctx.mounted) {
              setModalState(() {
                availableSlots = slots;
                final bookable = getBookableSlots();
                if (selectedSlot == null || !bookable.any((s) => s['slot_time'] == selectedSlot)) {
                  selectedSlot = bookable.isNotEmpty ? bookable.first['slot_time'] as String? : null;
                }
                loadingSlots = false;
              });
            }
          }

          if (isRescheduling && availableSlots.isEmpty && !loadingSlots && !hasInitiatedFetch) {
            hasInitiatedFetch = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) {
                fetchDocSlots();
              }
            });
          }

          Future<void> submitAndSchedule() async {
            if (selectedSlot == null) return;
            Navigator.pop(ctx);
            try {
              await TeleConsultationService.scheduleConsultation(
                id: tc.id,
                doctorId: _doctorDocId,
                doctorName: _doctorDocName,
                doctorPhone: widget.profile.phone ?? '9494949494',
                doctorEmail: widget.profile.email ?? 'admin@abhayam.in',
                hospitalName: 'PSG Hospitals, Coimbatore',
                appointmentDate: DateFormat('yyyy-MM-dd').format(selectedDate),
                slotTime: selectedSlot!,
                meetLink: meetLinkCtrl.text.trim().isNotEmpty && !meetLinkCtrl.text.trim().contains('jit.si') ? meetLinkCtrl.text.trim() : 'https://meet.google.com/cmc-opvv-ndz',
              );

              await _loadData();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✅ Appointment ${tc.appointmentNumber} Scheduled for $selectedSlot! Confirmation emails sent to Doctor and Beneficiary.'),
                    backgroundColor: const Color(0xFF16A34A),
                    duration: const Duration(seconds: 4),
                  ),
                );
              }
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error scheduling: $e'), backgroundColor: AppColors.red),
                );
              }
            }
          }

          final screenHeight = MediaQuery.of(ctx).size.height;
          final screenWidth = MediaQuery.of(ctx).size.width;

          return Dialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: screenWidth > 640 ? 620 : screenWidth * 0.95,
              constraints: BoxConstraints(maxHeight: screenHeight * 0.88),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── 1. PINNED HEADER ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F766E).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.video_call_rounded, color: Color(0xFF0F766E), size: 22),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Text(
                                    tc.appointmentNumber,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: _AdminPalette.navy),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: tc.isPending ? const Color(0xFFFEF3C7) : (tc.status.toLowerCase() == 'cancelled' ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7)),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      tc.status.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: tc.isPending ? const Color(0xFFB45309) : (tc.status.toLowerCase() == 'cancelled' ? AppColors.red : const Color(0xFF15803D)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                'Created: ${DateFormat('MMM d, yyyy · hh:mm a').format(tc.createdAt)}',
                                style: const TextStyle(fontSize: 10.5, color: _AdminPalette.muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // ── 2. SCROLLABLE CONTENT BODY ──
                  Flexible(
                    child: Scrollbar(
                      controller: modalScrollCtrl,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: modalScrollCtrl,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Beneficiary / Patient Information
                            const Text('Beneficiary / Patient Information 👤', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _AdminPalette.navy)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _AdminPalette.border),
                        ),
                        child: Column(
                          children: [
                            _detailRow('Patient Name:', tc.beneficiaryName, isBold: true),
                            const SizedBox(height: 5),
                            _detailRow('Phone Number:', tc.beneficiaryPhone.isNotEmpty ? tc.beneficiaryPhone : '—'),
                            const SizedBox(height: 5),
                            _detailRow('Age & Blood Group:', '${tc.beneficiaryAge != null ? "${tc.beneficiaryAge} yrs" : "—"} · ${tc.beneficiaryBloodGroup ?? "—"}'),
                            if (tc.preferredSlot != null && tc.preferredSlot!.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              _detailRow('Preferred Time:', tc.preferredSlot!, color: const Color(0xFF0F766E), isBold: true),
                            ],
                            if (tc.reason != null && tc.reason!.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              _detailRow('Medical Complaint:', tc.reason!, isBold: true),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (isRescheduling) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.edit_calendar_rounded, color: Color(0xFF16A34A), size: 18),
                                  const SizedBox(width: 8),
                                  Text(
                                    tc.isScheduled ? 'Reschedule Appointment Slot 🩺' : 'Assign Doctor & 30-Min Time Slot 🩺',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: Color(0xFF15803D)),
                                  ),
                                  const Spacer(),
                                  if (tc.isScheduled)
                                    TextButton(
                                      onPressed: () => setModalState(() => isRescheduling = false),
                                      child: const Text('Back to Details', style: TextStyle(fontSize: 11.5)),
                                    ),
                                ],
                              ),
                              const Divider(height: 16, color: Color(0xFFBBF7D0)),

                              // Doctor Card
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: Row(
                                  children: [
                                    const CircleAvatar(
                                      radius: 14,
                                      backgroundColor: Color(0xFF16A34A),
                                      child: Icon(Icons.medical_services_rounded, color: Colors.white, size: 15),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Specialist Doctor: $_doctorDocName', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFF15803D))),
                                          const Text('Geriatric Specialist · PSG Hospitals, Coimbatore', style: TextStyle(fontSize: 11, color: Color(0xFF166534))),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),

                              const Text('1. Select Appointment Date:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _AdminPalette.navy)),
                              const SizedBox(height: 5),
                              InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: selectedDate,
                                    firstDate: DateTime.now().subtract(const Duration(days: 1)),
                                    lastDate: DateTime.now().add(const Duration(days: 30)),
                                  );
                                  if (picked != null) {
                                    setModalState(() => selectedDate = picked);
                                    fetchDocSlots();
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFCBD5E1)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF0F766E)),
                                      const SizedBox(width: 8),
                                      Text(
                                        DateFormat('EEEE, d MMMM yyyy').format(selectedDate),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: _AdminPalette.navy),
                                      ),
                                      const Spacer(),
                                      const Icon(Icons.arrow_drop_down, color: _AdminPalette.muted),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  const Text('2. Choose 30-Minute Time Slot:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _AdminPalette.navy)),
                                  if (selectedSlot != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF16A34A).withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text('Selected: $selectedSlot', style: const TextStyle(color: Color(0xFF15803D), fontSize: 11, fontWeight: FontWeight.bold)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (loadingSlots)
                                const Center(child: Padding(padding: EdgeInsets.all(12), child: AppProgressIndicator(strokeWidth: 2)))
                              else if (getBookableSlots().isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFFCA5A5)),
                                  ),
                                  child: Row(
                                    children: const [
                                      Icon(Icons.event_busy_rounded, color: AppColors.red, size: 20),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          '⚠️ No available slots on this date. Dr. J S Bhuvaneswaran has marked all slots unavailable or they are already booked. Please choose another date.',
                                          style: TextStyle(color: AppColors.red, fontSize: 12, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else ...[
                                Builder(builder: (_) {
                                  final bookableSlots = getBookableSlots();
                                  Widget buildSlotCard(Map<String, dynamic> s) {
                                    final slotLabel = s['slot_time'] as String;
                                    final isSelected = selectedSlot == slotLabel;

                                    return InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => setModalState(() => selectedSlot = slotLabel),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isSelected ? const Color(0xFF0F766E) : Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: isSelected ? const Color(0xFF0F766E) : const Color(0xFF10B981),
                                            width: isSelected ? 1.8 : 1.0,
                                          ),
                                          boxShadow: [
                                            if (isSelected)
                                              BoxShadow(
                                                color: const Color(0xFF0F766E).withOpacity(0.25),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              isSelected ? Icons.check_circle_rounded : Icons.access_time_rounded,
                                              size: 13.5,
                                              color: isSelected ? Colors.white : const Color(0xFF10B981),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  slotLabel,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                                    color: isSelected ? Colors.white : _AdminPalette.navy,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }

                                  return Column(
                                    children: [
                                      for (int i = 0; i < bookableSlots.length; i += 2) ...[
                                        Row(
                                          children: [
                                            Expanded(child: buildSlotCard(bookableSlots[i])),
                                            const SizedBox(width: 8),
                                            if (i + 1 < bookableSlots.length)
                                              Expanded(child: buildSlotCard(bookableSlots[i + 1]))
                                            else
                                              const Expanded(child: SizedBox()),
                                          ],
                                        ),
                                        const SizedBox(height: 7),
                                      ],
                                    ],
                                  );
                                }),
                              ],
                              const SizedBox(height: 12),

                              const Text('3. Video Consultation Link (Auto-Generated):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: _AdminPalette.navy)),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF16A34A).withOpacity(0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.video_camera_front_rounded, color: Color(0xFF16A34A), size: 20),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: const [
                                          Text(
                                            'Google Meet: Dr. J S Bhuvaneswaran',
                                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _AdminPalette.navy),
                                          ),
                                          SizedBox(height: 2),
                                          Text(
                                            'https://meet.google.com/cmc-opvv-ndz',
                                            style: TextStyle(fontSize: 11.5, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF16A34A),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        '⚡ Automatic',
                                        style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              // Dual Email Notice Banner
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF86EFAC)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.mark_email_read_rounded, color: Color(0xFF15803D), size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '📧 Confirmation emails with full meeting details & Google Meet link will be dispatched automatically to Doctor ($_doctorDocName) and Beneficiary (${tc.beneficiaryName}) upon clicking Submit.',
                                        style: const TextStyle(fontSize: 11, color: Color(0xFF14532D), fontWeight: FontWeight.w600, height: 1.3),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (tc.isScheduled) ...[
                        const Text('Specialist Doctor & Slot Details 🩺', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _AdminPalette.navy)),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const CircleAvatar(
                                    radius: 14,
                                    backgroundColor: Color(0xFF16A34A),
                                    child: Icon(Icons.medical_services_rounded, color: Colors.white, size: 15),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tc.doctorName ?? _doctorDocName,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF15803D)),
                                        ),
                                        Text(
                                          tc.hospitalName ?? 'PSG Hospitals, Coimbatore',
                                          style: const TextStyle(fontSize: 11, color: Color(0xFF166534)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 14, color: Color(0xFFBBF7D0)),
                              _detailRow('Appointment Date:', tc.appointmentDate ?? '—', isBold: true),
                              const SizedBox(height: 5),
                              _detailRow('Time Slot:', tc.slotTime ?? '—', color: const Color(0xFF16A34A), isBold: true),
                              if (tc.doctorPhone != null && tc.doctorPhone!.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                _detailRow('Doctor Phone:', tc.doctorPhone!),
                              ],
                              const SizedBox(height: 8),
                              if (tc.meetLink.isNotEmpty) ...[
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFCBD5E1)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.link_rounded, size: 16, color: Color(0xFF0F766E)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          tc.meetLink,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11.5, color: _AdminPalette.navy, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Copy Link',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(Icons.copy_rounded, size: 15, color: Color(0xFF0F766E)),
                                        onPressed: () {
                                          Clipboard.setData(ClipboardData(text: tc.meetLink));
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Video meeting link copied!')),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ] else if (tc.status.toLowerCase() == 'cancelled') ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.cancel_rounded, color: AppColors.red, size: 20),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'This Tele-Consultation was cancelled.\nYou can click "Re-Assign Doctor & Slot" below to reactivate it.',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF991B1B), height: 1.3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            const Divider(height: 1),

            // ── 3. PINNED FOOTER (Always docked at bottom of modal dialog) ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
              ),
              child: Builder(builder: (_) {
                if (isRescheduling) {
                  return Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 2,
                          ),
                          icon: const Icon(Icons.check_circle_rounded, size: 18),
                          label: Text(
                            selectedSlot != null ? 'Confirm Appointment ($selectedSlot) 🚀' : 'Select a Slot Above',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          onPressed: selectedSlot == null ? null : submitAndSchedule,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          foregroundColor: AppColors.red,
                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                        child: Text(tc.isScheduled ? 'Back' : 'Cancel Request', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () {
                          if (tc.isScheduled) {
                            setModalState(() => isRescheduling = false);
                          } else {
                            Navigator.pop(ctx);
                            _cancelConsultation(tc);
                          }
                        },
                      ),
                    ],
                  );
                } else if (tc.isScheduled) {
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                        icon: const Icon(Icons.video_call_rounded, size: 16),
                        label: const Text('Join Video Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () => _openMeetLink(tc.meetLink),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          backgroundColor: const Color(0xFFF0FDF4),
                          foregroundColor: const Color(0xFF0F766E),
                          side: const BorderSide(color: Color(0xFF99F6E4)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        icon: const Icon(Icons.edit_calendar_rounded, size: 15),
                        label: const Text('Reschedule Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () {
                          setModalState(() {
                            isRescheduling = true;
                            availableSlots = [];
                          });
                        },
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          foregroundColor: AppColors.red,
                          side: const BorderSide(color: Color(0xFFFCA5A5)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        icon: const Icon(Icons.cancel_outlined, size: 15),
                        label: const Text('Cancel Meeting', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _cancelConsultation(tc);
                        },
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          backgroundColor: const Color(0xFFDCFCE7),
                          foregroundColor: const Color(0xFF15803D),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 15, color: Color(0xFF16A34A)),
                        label: const Text('Mark Completed', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _markCompleted(tc);
                        },
                      ),
                    ],
                  );
                } else if (tc.status.toLowerCase() == 'cancelled') {
                  return SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Re-Assign Doctor & Schedule Slot', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                      onPressed: () {
                        setModalState(() {
                          isRescheduling = true;
                          availableSlots = [];
                        });
                      },
                    ),
                  );
                } else {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  );
                }
              }),
            ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool isBold = false, Color? color}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(label, style: const TextStyle(fontSize: 12, color: _AdminPalette.muted, fontWeight: FontWeight.w600)),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color ?? _AdminPalette.text,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _cancelConsultation(TeleConsultation tc) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 26),
            SizedBox(width: 8),
            Text('Cancel Tele-Consultation?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _AdminPalette.navy)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to cancel appointment ${tc.appointmentNumber} for ${tc.beneficiaryName}?',
                style: const TextStyle(fontSize: 13.5, color: _AdminPalette.text, height: 1.35)),
            const SizedBox(height: 14),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Cancellation Reason (Optional)',
                hintText: 'e.g. Beneficiary requested cancel / Doctor unavailable',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Appointment')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Cancel Appointment', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (ok == true) {
      await TeleConsultationService.updateConsultation(tc.id, status: 'cancelled');
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Appointment ${tc.appointmentNumber} cancelled successfully.'),
            backgroundColor: AppColors.red,
          ),
        );
      }
    }
  }

  Future<void> _markCompleted(TeleConsultation tc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Mark Consultation Completed?'),
        content: Text('Are you sure you want to mark ${tc.appointmentNumber} as completed?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark Completed', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (ok == true) {
      await TeleConsultationService.updateConsultation(tc.id, status: 'completed');
      await _loadData();
    }
  }
}
