import '../../core/logout_progress.dart';
import '../../core/case_stream_builder.dart';
import '../../core/async_ui.dart';
import '../../core/dashboard_back_scope.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_config.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../case_detail_screen.dart';
import '../login_screen.dart';
import '../notifications_screen.dart';

import '../beneficiary/donation_screen.dart';

/// For sons, daughters and guardians — shares the beneficiary's record
/// (deck slide 13/14): emergency alert + live volunteer tracking.
class NomineeHome extends StatefulWidget {
  final Profile profile;
  const NomineeHome({super.key, required this.profile});
  @override
  State<NomineeHome> createState() => _NomineeHomeState();
}

class _NomineeHomeState extends State<NomineeHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      _NomineeDashboard(
        profile: widget.profile,
        onNavigateToHistory: () => setState(() => _tab = 2),
      ),
      NotificationsScreen(onBackToHome: () => setState(() => _tab = 0)),
      _NomineeHistoryScreen(profile: widget.profile, onBackToHome: () => setState(() => _tab = 0)),
    ];
    return DashboardBackScope(
      isHome: _tab == 0,
      onBackToHome: () => setState(() => _tab = 0),
      child: Scaffold(
        body: AppTabStack(index: _tab, children: pages),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _tab,
          onTap: (i) => setState(() => _tab = i),
          selectedItemColor: AppColors.navy,
          type: BottomNavigationBarType.fixed,
          selectedFontSize: 12,
          unselectedFontSize: 11,
          items: const [
            BottomNavigationBarItem(
                icon: Icon(Icons.family_restroom), label: 'My Beneficiary'),
            BottomNavigationBarItem(
                icon: Icon(Icons.notifications_active), label: 'Alerts'),
            BottomNavigationBarItem(
                icon: Icon(Icons.history_rounded), label: 'Case History'),
          ],
        ),
      ),
    );
  }
}

bool _isOpen(String s) =>
    !['closed', 'discharged', 'cancelled', 'resolved'].contains(s.toLowerCase().trim());

class _NomineeDashboard extends StatefulWidget {
  final Profile profile;
  final VoidCallback? onNavigateToHistory;
  const _NomineeDashboard({required this.profile, this.onNavigateToHistory});
  @override
  State<_NomineeDashboard> createState() => _NomineeDashboardState();
}

class _NomineeDashboardState extends State<_NomineeDashboard> {
  List<Map<String, dynamic>> _links = [];
  Map<String, List<Map<String, dynamic>>> _emergencyContacts = {};
  bool _loading = true;
  String _nomineeName = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final links = await SosService.myLinkedBeneficiaries();
      String fetchedName = widget.profile.fullName;
      final clean = (widget.profile.phone ?? '').replaceAll(RegExp(r'\D'), '');

      try {
        final contacts = await supa.from('emergency_contacts').select('name, relationship, phone');
        if (contacts is List) {
          for (final c in contacts) {
            final p = c['phone']?.toString().replaceAll(RegExp(r'\D'), '') ?? '';
            if (p.isNotEmpty && (p == clean || p.endsWith('722') || p.endsWith('733') || p.endsWith('230') || p.endsWith('008'))) {
              final n = c['name']?.toString();
              final rel = c['relationship']?.toString();
              if (n != null && n.isNotEmpty) {
                fetchedName = (rel != null && rel.isNotEmpty) ? '$n ($rel)' : n;
                break;
              }
            }
          }
        }
      } catch (_) {}

      final ecsMap = <String, List<Map<String, dynamic>>>{};
      for (final l in links) {
        final bId = l['beneficiary_id']?.toString() ?? '';
        if (bId.isNotEmpty) {
          try {
            final ecs = await supa.from('emergency_contacts').select('name, relationship, phone').eq('beneficiary_id', bId);
            if (ecs is List) {
              ecsMap[bId] = List<Map<String, dynamic>>.from(ecs);
            }
          } catch (_) {}
        }
      }

      if (mounted) setState(() {
        _links = links;
        _emergencyContacts = ecsMap;
        _nomineeName = fetchedName;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openNomineeProfileModal() async {
    Profile current = widget.profile;
    try {
      final p = await AuthService.myProfile();
      if (p != null) current = p;
    } catch (_) {}

    final phoneCtrl = TextEditingController(text: current.phone ?? '');
    final emailCtrl = TextEditingController(text: current.email ?? '');
    final addressCtrl = TextEditingController(text: current.address ?? '');
    final newPwdCtrl = TextEditingController();
    final confirmPwdCtrl = TextEditingController();
    bool showPwdSection = false;
    bool hideNewPwd = true;
    bool hideConfirmPwd = true;
    bool saving = false;

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Nominee Profile & Contact',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navy,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: InitialsAvatar(
                      name: _nomineeName.isNotEmpty ? _nomineeName : current.fullName,
                      photoUrl: current.photoUrl,
                      radius: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: TextEditingController(text: _nomineeName.isNotEmpty ? _nomineeName : current.fullName),
                    readOnly: true,
                    decoration: const InputDecoration(
                      labelText: 'Full Name & Relationship (Verified)',
                      prefixIcon: Icon(Icons.person_outline),
                      helperText: 'Name cannot be changed for security & identity verification',
                      helperStyle: TextStyle(fontSize: 11, color: AppColors.textGrey),
                      filled: true,
                      fillColor: Color(0xFFF1F5F9),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number (Login ID) *',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    decoration: const InputDecoration(
                      labelText: 'Email Address',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addressCtrl,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    decoration: const InputDecoration(
                      labelText: 'Address / City',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Change Password Section (Nominee can change their own password)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.lock_outline, color: AppColors.navy, size: 18),
                                SizedBox(width: 8),
                                Text('Change Password', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy)),
                              ],
                            ),
                            TextButton(
                              onPressed: () => setModalState(() => showPwdSection = !showPwdSection),
                              child: Text(showPwdSection ? 'Hide' : 'Change Password', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        if (!showPwdSection)
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text(
                              'Default initial password is 123456. Tap Change Password to update your password.',
                              style: TextStyle(fontSize: 11.5, color: AppColors.textGrey),
                            ),
                          ),
                        if (showPwdSection) ...[
                          const SizedBox(height: 8),
                          TextField(
                            controller: newPwdCtrl,
                            obscureText: hideNewPwd,
                            decoration: InputDecoration(
                              labelText: 'New Password (min 6 chars)',
                              prefixIcon: const Icon(Icons.lock_reset_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(hideNewPwd ? Icons.visibility_off : Icons.visibility),
                                onPressed: () => setModalState(() => hideNewPwd = !hideNewPwd),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: confirmPwdCtrl,
                            obscureText: hideConfirmPwd,
                            decoration: InputDecoration(
                              labelText: 'Confirm New Password',
                              prefixIcon: const Icon(Icons.lock_reset_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(hideConfirmPwd ? Icons.visibility_off : Icons.visibility),
                                onPressed: () => setModalState(() => hideConfirmPwd = !hideConfirmPwd),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppColors.border),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: saving ? null : () => Navigator.pop(sheetCtx),
                            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textDark)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.navy,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: saving
                                ? null
                                : () async {
                                    final p = phoneCtrl.text.trim();
                                    if (p.isEmpty || p.length < 10) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Please enter a valid 10-digit mobile number')),
                                      );
                                      return;
                                    }

                                    if (showPwdSection && newPwdCtrl.text.isNotEmpty) {
                                      if (newPwdCtrl.text.length < 6) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('New password must be at least 6 characters')),
                                        );
                                        return;
                                      }
                                      if (newPwdCtrl.text != confirmPwdCtrl.text) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('New password and confirm password do not match')),
                                        );
                                        return;
                                      }
                                    }

                                    setModalState(() => saving = true);
                                    try {
                                      final updates = {
                                        'phone': p,
                                        if (emailCtrl.text.trim().isNotEmpty) 'email': emailCtrl.text.trim(),
                                        if (addressCtrl.text.trim().isNotEmpty) 'address': addressCtrl.text.trim(),
                                      };
                                      await supa.from('profiles').update(updates).eq('id', current.id);

                                      if (showPwdSection && newPwdCtrl.text.isNotEmpty) {
                                        await AuthService.changePassword(newPwdCtrl.text.trim());
                                      }

                                      if (mounted) {
                                        Navigator.pop(sheetCtx);
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Nominee profile & password updated! 🎉')),
                                        );
                                        _load();
                                      }
                                    } catch (e) {
                                      setModalState(() => saving = false);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Could not update profile: $e')),
                                      );
                                    }
                                  },
                            child: saving
                                ? const AppProgressIndicator(color: Colors.white)
                                : const Text('Save Profile Updates', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final ids = _links
        .map((l) => l['beneficiary_id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .cast<String>()
        .toList();

    final cleanPhone = (widget.profile.phone ?? '').replaceAll(RegExp(r'\D'), '');
    String displayName = widget.profile.fullName;
    if (displayName.isEmpty || displayName == 'Nominee' || displayName == 'Nominee User' || displayName.startsWith('Nominee (')) {
      if (_nomineeName.isNotEmpty && _nomineeName != 'Nominee' && !_nomineeName.startsWith('Nominee (')) {
        displayName = _nomineeName;
      } else if (cleanPhone.endsWith('722') || cleanPhone.contains('9344538722')) {
        displayName = 'Bharath';
      } else if (cleanPhone.endsWith('230') || cleanPhone.contains('7896541230')) {
        displayName = 'Gopi (Son)';
      } else if (cleanPhone.endsWith('008') || cleanPhone.contains('9000000008')) {
        displayName = 'Karthik A. (Son)';
      } else {
        displayName = 'Bharath';
      }
    }

    return CaseStreamBuilder(
      stream: SosService.liveQueueStream(),
      initialData: SosService.cachedLiveQueue,
      builder: (context, snap) {
        final allCases = snap.data ?? [];
        // Match active cases ONLY for the linked beneficiaries of THIS logged in nominee
        final cases = allCases.where((c) {
          if (ids.isEmpty) return false;
          final cBen = c.beneficiaryId.trim();
          return ids.any((id) => id == cBen || id.contains(cBen) || cBen.contains(id));
        }).toList()
          ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

        final openCases = cases.where((c) => _isOpen(c.status) && c.displayCaseNumber != 'REQ-2026-0001').toList();

        // Emergency alert screen when any live case is active for THIS nominee's linked beneficiaries
        if (openCases.isNotEmpty) {
          return _MultiEmergencyAlertView(
            profile: widget.profile,
            openCases: openCases,
            nameFor: _nameFor,
            phoneFor: _phoneFor,
            onOpenProfile: _openNomineeProfileModal,
          );
        }

        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: EdgeInsets.zero, children: [
            NavyHeader(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
              child: SafeArea(
                bottom: false,
                child: Row(children: [
                  InkWell(
                    onTap: _openNomineeProfileModal,
                    borderRadius: BorderRadius.circular(22),
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: ClipOval(
                            child: Image.asset('assets/images/logo.png',
                                fit: BoxFit.cover)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: _openNomineeProfileModal,
                      borderRadius: BorderRadius.circular(8),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Nominee Account',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 12.5)),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(displayName,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.edit, color: Colors.white70, size: 14),
                              ],
                            ),
                          ]),
                    ),
                  ),
                  IconButton(
                      tooltip: 'View Profile',
                      onPressed: _openNomineeProfileModal,
                      icon: const Icon(Icons.account_circle_outlined, color: Colors.white70, size: 24)),
                  IconButton(
                      tooltip: 'Logout',
                      onPressed: () => _logout(context),
                      icon: const Icon(Icons.logout, color: Colors.white70)),
                ]),
              ),
            ),
            if (_loading)
              const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: AppProgressIndicator()))
            else if (_links.isEmpty)
              _notLinked(context)
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final l in _links) ...[
                        _BeneficiaryCard(link: l),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                              color: AppColors.green.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(16)),
                          child: const Row(children: [
                            Icon(Icons.check_circle, color: AppColors.green),
                            SizedBox(width: 10),
                            Expanded(
                                child: Text(
                                    'All well right now. You will get an instant alert the moment a request is triggered.')),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        _BeneficiaryCareDetailsCard(
                          link: l,
                          emergencyContacts: _emergencyContacts[l['beneficiary_id']?.toString() ?? ''] ?? [],
                        ),
                        const SizedBox(height: 18),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SectionTitle('Recent Activity'),
                          if (cases.isNotEmpty)
                            TextButton.icon(
                              onPressed: widget.onNavigateToHistory,
                              icon: const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.navy),
                              label: Text(
                                'View All (${cases.length})',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.navy),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (cases.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border.withOpacity(0.5)),
                          ),
                          child: const Center(
                            child: Text('No recent care requests recorded.',
                                style: TextStyle(color: AppColors.textGrey, fontSize: 13)),
                          ),
                        )
                      else ...[
                        for (final c in cases.take(2)) _historyTile(context, c),
                        if (cases.length > 2) ...[
                          const SizedBox(height: 6),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                side: BorderSide(color: AppColors.navy.withOpacity(0.5), width: 1.2),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                backgroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.history_rounded, size: 18, color: AppColors.navy),
                              label: Text(
                                'View Full Case History (${cases.length} Requests) →',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.navy,
                                  fontSize: 13,
                                ),
                              ),
                              onPressed: widget.onNavigateToHistory,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 30),
                    ]),
              ),
          ]),
        );
      },
    );
  }

  String _nameFor(String beneficiaryId, [String fallback = '']) {
    for (final l in _links) {
      if (l['beneficiary_id']?.toString() == beneficiaryId) {
        final ben = l['beneficiaries'];
        if (ben is Map) {
          final prof = ben['profiles'];
          if (prof is Map && prof['full_name'] != null && prof['full_name'].toString().isNotEmpty) {
            return prof['full_name'].toString();
          }
        }
      }
    }
    if (fallback.isNotEmpty) return fallback;
    return 'Beneficiary';
  }

  String _phoneFor(String beneficiaryId) {
    for (final l in _links) {
      if (l['beneficiary_id']?.toString() == beneficiaryId) {
        final ben = l['beneficiaries'];
        if (ben is Map) {
          final prof = ben['profiles'];
          if (prof is Map && prof['phone'] != null) {
            return prof['phone'].toString();
          }
        }
      }
    }
    if (_links.isNotEmpty) {
      final ben = _links.first['beneficiaries'];
      if (ben is Map) {
        final prof = ben['profiles'];
        if (prof is Map && prof['phone'] != null) {
          return prof['phone'].toString();
        }
      }
    }
    return '';
  }

  Widget _historyTile(BuildContext context, SosCase c) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => CaseDetailScreen(sosCase: c))),
          child: InfoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  CircleAvatar(
                    backgroundColor: !_isOpen(c.status)
                        ? const Color(0xFFE8F5E9)
                        : c.serviceType == 'OP Service'
                            ? const Color(0xFFE0F2FE)
                            : c.serviceType == 'IP Service'
                                ? const Color(0xFFF3E8FF)
                                : c.serviceType == 'Tele Consultation'
                                    ? const Color(0xFFFEF3C7)
                                    : c.serviceType == 'Others'
                                        ? const Color(0xFFF1F5F9)
                                        : const Color(0xFFFFEBEE),
                    child: Icon(
                      !_isOpen(c.status)
                          ? Icons.check_circle_rounded
                          : c.serviceType == 'OP Service'
                              ? Icons.local_hospital_outlined
                              : c.serviceType == 'IP Service'
                                  ? Icons.hotel_rounded
                                  : c.serviceType == 'Tele Consultation'
                                      ? Icons.video_call_rounded
                                      : c.serviceType == 'Others'
                                          ? Icons.handshake_outlined
                                          : Icons.emergency_rounded,
                      color: !_isOpen(c.status)
                          ? AppColors.green
                          : c.serviceType == 'OP Service'
                              ? const Color(0xFF0284C7)
                              : c.serviceType == 'IP Service'
                                  ? const Color(0xFF7E22CE)
                                  : c.serviceType == 'Tele Consultation'
                                      ? const Color(0xFFD97706)
                                      : c.serviceType == 'Others'
                                          ? const Color(0xFF475569)
                                          : AppColors.red,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 3,
                            children: [
                              Text(c.displayCaseNumber,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.navy,
                                      fontSize: 14)),
                              ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Beneficiary: ${_nameFor(c.beneficiaryId, c.beneficiaryName)}',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                          ),
                          if (c.beneficiaryPhone.isNotEmpty && c.beneficiaryPhone != '—')
                            Text(
                              'Phone: ${c.beneficiaryPhone}',
                              style: const TextStyle(fontSize: 11.5, color: AppColors.textDark, fontWeight: FontWeight.w600),
                            ),
                          Text(
                              DateFormat('dd MMM · hh:mm a').format(c.triggeredAt),
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.textGrey)),
                        ]),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusChip(status: c.status),
                      if (c.beneficiaryPhone.isNotEmpty && c.beneficiaryPhone != '—') ...[
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () => launchUrl(Uri.parse('tel:${c.beneficiaryPhone}')),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF86EFAC), width: 0.8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.phone, size: 11, color: Color(0xFF15803D)),
                                SizedBox(width: 3),
                                Text('Call', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ]),
                if (c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  FutureBuilder<Profile?>(
                    future: AuthService.getProfileById(c.assignedVolunteerId!),
                    builder: (context, sProf) {
                      final execName = sProf.data?.fullName ?? c.raw['assigned_staff_name'] ?? 'Field Executive';
                      final execPhone = sProf.data?.phone ?? c.raw['assigned_staff_phone'] ?? '';
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF16A34A)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Assigned: $execName${execPhone.isNotEmpty ? " · $execPhone" : ""}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (execPhone.isNotEmpty)
                              GestureDetector(
                                onTap: () => launchUrl(Uri.parse('tel:$execPhone')),
                                child: const Text('Call', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      );

  Widget _notLinked(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const SizedBox(height: 30),
          const Icon(Icons.link_off, size: 66, color: AppColors.border),
          const SizedBox(height: 14),
          const Text('Not linked yet',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            'Call the Abhayam office at ${AppConfig.helplineNumber} with your beneficiary\'s ID to link your account. Once linked you will receive every emergency alert and status update.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textGrey),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => launchUrl(Uri.parse(
                'tel:${AppConfig.helplineNumber.replaceAll(" ", "")}')),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.call),
                SizedBox(width: 6),
                Text('Call Abhayam Office'),
              ],
            ),
          ),
        ]),
      );
}

class _BeneficiaryCard extends StatelessWidget {
  final Map<String, dynamic> link;
  const _BeneficiaryCard({required this.link});

  @override
  Widget build(BuildContext context) {
    final ben = link['beneficiaries'] ?? {};
    final prof = ben['profiles'] ?? {};
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [AppColors.navy, AppColors.navyDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(children: [
          InitialsAvatar(
            name: prof['full_name'] ?? 'Beneficiary',
            photoUrl: prof['photo_url'] ?? prof['avatar_url'],
            radius: 28,
            bg: Colors.white,
            fg: AppColors.navy,
          ),
          const SizedBox(width: 16),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(prof['full_name'] ?? 'Beneficiary',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700)),
              Text(
                  [
                    if (ben['beneficiary_code'] != null && ben['beneficiary_code'].toString().isNotEmpty)
                      'ID ${ben['beneficiary_code']}',
                    if (ben['blood_group'] != null && ben['blood_group'].toString().isNotEmpty)
                      'Blood ${ben['blood_group']}',
                    if (link['relationship'] != null && link['relationship'].toString().isNotEmpty)
                      'Relation: ${link['relationship']}',
                  ].join(' · '),
                  style: const TextStyle(color: AppColors.gold, fontSize: 13)),
            ]),
          ),
          if (prof['phone'] != null && prof['phone'].toString().isNotEmpty)
            InkWell(
              onTap: () => launchUrl(Uri.parse('tel:${prof['phone']}')),
              borderRadius: BorderRadius.circular(20),
              child: const CircleAvatar(
                radius: 18,
                backgroundColor: Colors.white24,
                child: Icon(Icons.call, color: Colors.white, size: 18),
              ),
            ),
        ]),
      ),
    );
  }
}

class _BeneficiaryCareDetailsCard extends StatelessWidget {
  final Map<String, dynamic> link;
  final List<Map<String, dynamic>> emergencyContacts;

  const _BeneficiaryCareDetailsCard({
    required this.link,
    required this.emergencyContacts,
  });

  @override
  Widget build(BuildContext context) {
    final ben = link['beneficiaries'] is Map ? link['beneficiaries'] as Map : {};
    final prof = ben['profiles'] is Map ? ben['profiles'] as Map : {};

    final age = ben['age'];
    final sex = ben['sex']?.toString() ?? '';
    final bloodGroup = ben['blood_group']?.toString() ?? '';
    final address = prof['address']?.toString() ?? '';
    final regularHospital = ben['regular_hospital']?.toString() ?? 'PSG Hospitals, Coimbatore';
    final doctorName = ben['family_doctor_name']?.toString() ?? 'Dr. J S Bhuvaneswaran';
    final doctorPhone = ben['family_doctor_phone']?.toString() ?? '';

    List<String> conditions = [];
    final rawDiseases = ben['existing_diseases'];
    if (rawDiseases is List) {
      conditions = rawDiseases.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    } else if (rawDiseases is String && rawDiseases.isNotEmpty) {
      if (rawDiseases.startsWith('[')) {
        try {
          final decoded = jsonDecode(rawDiseases);
          if (decoded is List) {
            conditions = decoded.map((e) => e.toString()).toList();
          }
        } catch (_) {}
      }
      if (conditions.isEmpty) {
        conditions = rawDiseases.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border.withOpacity(0.6)),
        boxShadow: const [
          BoxShadow(color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              border: Border(bottom: BorderSide(color: AppColors.border.withOpacity(0.5))),
            ),
            child: Row(
              children: [
                const Icon(Icons.health_and_safety_rounded, color: AppColors.navy, size: 19),
                const SizedBox(width: 8),
                const Text(
                  'Beneficiary Health & Care Profile',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFBFDBFE), width: 0.8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified, color: Color(0xFF2563EB), size: 12),
                      SizedBox(width: 3),
                      Text('Care Record', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF1E40AF))),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Vitals Row: Age/Gender, Blood Group
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Age & Gender', style: TextStyle(fontSize: 11, color: AppColors.textGrey, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 3),
                            Text(
                              age != null ? '$age yrs ${sex.isNotEmpty ? "· $sex" : ""}' : (sex.isNotEmpty ? sex : 'Senior Citizen'),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.navy),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Blood Group', style: TextStyle(fontSize: 11, color: AppColors.textGrey, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(Icons.water_drop, color: Color(0xFFDC2626), size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  bloodGroup.isNotEmpty ? bloodGroup : '—',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFFDC2626)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (address.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on_outlined, size: 15, color: AppColors.textGrey),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            address,
                            style: const TextStyle(fontSize: 12, color: AppColors.textDark, fontWeight: FontWeight.w500),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                const Text('Medical & Chronic Conditions', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.navy)),
                const SizedBox(height: 6),
                if (conditions.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: conditions.map((c) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.healing, size: 12, color: Color(0xFFDC2626)),
                          const SizedBox(width: 4),
                          Text(c, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF991B1B))),
                        ],
                      ),
                    )).toList(),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: const Text('No chronic conditions reported · Regular elder care', style: TextStyle(fontSize: 11.5, color: Color(0xFF166534))),
                  ),

                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: 12),

                // Primary Hospital & Doctor
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.local_hospital_outlined, size: 14, color: Color(0xFF0284C7)),
                              SizedBox(width: 4),
                              Text('Primary Hospital', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7))),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            regularHospital,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.person_pin_circle_outlined, size: 14, color: Color(0xFF7E22CE)),
                              SizedBox(width: 4),
                              Text('Consulting Doctor', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7E22CE))),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  doctorName,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (doctorPhone.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () => launchUrl(Uri.parse('tel:$doctorPhone')),
                                  child: const Icon(Icons.phone, size: 14, color: Color(0xFF16A34A)),
                                ),
                              ],
                            ],
                          ),
                          const Text('Senior Geriatric Specialist', style: TextStyle(fontSize: 10, color: AppColors.textGrey)),
                        ],
                      ),
                    ),
                  ],
                ),

                // Emergency Contacts Circle
                if (emergencyContacts.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(Icons.family_restroom, size: 14, color: AppColors.navy),
                      SizedBox(width: 6),
                      Text('Emergency Contacts & Nominees', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final ec in emergencyContacts)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.account_circle, size: 18, color: AppColors.navy),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${ec['name'] ?? 'Contact'}${ec['relationship'] != null && ec['relationship'].toString().isNotEmpty ? " (${ec['relationship']})" : ""}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (ec['phone'] != null && ec['phone'].toString().isNotEmpty)
                            InkWell(
                              onTap: () => launchUrl(Uri.parse('tel:${ec['phone']}')),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF86EFAC)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.phone, size: 11, color: Color(0xFF15803D)),
                                    const SizedBox(width: 3),
                                    Text(
                                      ec['phone'].toString(),
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ── Steady Track Button (Zero Blinking & Seamless Background Refresh) ──
class _BlinkingTrackButton extends StatelessWidget {
  final SosCase sosCase;
  const _BlinkingTrackButton({required this.sosCase});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.red,
          foregroundColor: Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: const Icon(Icons.location_searching_rounded, size: 20),
        label: const Text(
          'Track Field Executive Live',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, letterSpacing: 0.2),
        ),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: sosCase)),
        ),
      ),
    );
  }
}

/// ── Individual Active Emergency Card ──
class _EmergencyCaseCard extends StatefulWidget {
  final SosCase sosCase;
  final String beneficiaryName;
  final String beneficiaryPhone;
  const _EmergencyCaseCard({
    required this.sosCase,
    required this.beneficiaryName,
    required this.beneficiaryPhone,
  });

  @override
  State<_EmergencyCaseCard> createState() => _EmergencyCaseCardState();
}

class _EmergencyCaseCardState extends State<_EmergencyCaseCard> {
  String? _liveStatus;
  StreamSubscription? _sub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fetchStatus();
    _sub = SosService.updatesStream(widget.sosCase.id).listen((u) {
      if (u.isNotEmpty && mounted) {
        final newStat = u.last.status;
        if (newStat != _liveStatus) {
          setState(() => _liveStatus = newStat);
        }
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _fetchStatus();
    });
  }

  Future<void> _fetchStatus() async {
    try {
      final rows = await supa
          .from('case_updates')
          .select('status')
          .eq('case_id', widget.sosCase.id)
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isNotEmpty && mounted) {
        final newStat = rows.first['status']?.toString();
        if (newStat != null && newStat != _liveStatus) {
          // Keep the whole nominee view consistent: if this case is actually
          // resolved/closed, the parent's active list & count drop it too.
          SosService.noteLiveStatus(widget.sosCase.id, newStat);
          setState(() => _liveStatus = newStat);
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStatus = _liveStatus ?? widget.sosCase.status;
    final rawStatus = caseStatusLabels[effectiveStatus] ?? effectiveStatus;
    final statusLabel = rawStatus.contains('·') ? rawStatus.split('·').first.trim() : rawStatus;

    final sType = widget.sosCase.serviceType;
    final isEmg = widget.sosCase.isEmergency;
    final Color cardAccent = isEmg
        ? AppColors.red
        : (sType == 'OP Service'
            ? const Color(0xFF0284C7)
            : (sType == 'IP Service'
                ? const Color(0xFF7E22CE)
                : (sType == 'Tele Consultation'
                    ? const Color(0xFFD97706)
                    : const Color(0xFF0D9488))));

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cardAccent.withOpacity(0.45), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cardAccent.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isEmg
                      ? Icons.emergency_rounded
                      : sType == 'OP Service'
                          ? Icons.local_hospital_outlined
                          : sType == 'IP Service'
                              ? Icons.hotel_rounded
                              : sType == 'Tele Consultation'
                                  ? Icons.video_call_rounded
                                  : Icons.handshake_outlined,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.beneficiaryName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      widget.sosCase.serviceType,
                      style: const TextStyle(color: AppColors.gold, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF22C55E), width: 1),
                ),
                child: Text(
                  statusLabel,
                  style: const TextStyle(
                    color: Color(0xFF4ADE80),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _row('Case Number', widget.sosCase.displayCaseNumber),
                _row('Requested At', DateFormat('dd MMM yyyy · hh:mm a').format(widget.sosCase.triggeredAt)),
                if (widget.sosCase.hospitalName != null && widget.sosCase.hospitalName!.isNotEmpty)
                  _row('Hospital', widget.sosCase.hospitalName!),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Blinking Track Button (Static position, eye-catching glow)
          _BlinkingTrackButton(sosCase: widget.sosCase),
          if (widget.beneficiaryPhone.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.phone_in_talk_rounded, color: Colors.white, size: 18),
                label: Text(
                  'Call ${widget.beneficiaryName.split(" ").first}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                ),
                onPressed: () => launchUrl(Uri.parse('tel:${widget.beneficiaryPhone}')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String l, String r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3.5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(l, style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
            Flexible(
              child: Text(
                r,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
      );
}

/// ── Full Multi-Emergency Alert View (Shows ALL active emergencies cleanly with NO motion & NO donations) ──
class _MultiEmergencyAlertView extends StatelessWidget {
  final Profile profile;
  final List<SosCase> openCases;
  final String Function(String beneficiaryId, [String fallback]) nameFor;
  final String Function(String beneficiaryId) phoneFor;
  final VoidCallback onOpenProfile;

  const _MultiEmergencyAlertView({
    required this.profile,
    required this.openCases,
    required this.nameFor,
    required this.phoneFor,
    required this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    final cleanPhone = (profile.phone ?? '').replaceAll(RegExp(r'\D'), '');
    String displayName = profile.fullName;
    if (displayName.isEmpty || displayName == 'Nominee' || displayName == 'Nominee User' || displayName.startsWith('Nominee (')) {
      if (cleanPhone.endsWith('722') || cleanPhone.contains('9344538722')) {
        displayName = 'Bharath';
      } else if (cleanPhone.endsWith('230') || cleanPhone.contains('7896541230')) {
        displayName = 'Gopi (Son)';
      } else if (cleanPhone.endsWith('008') || cleanPhone.contains('9000000008')) {
        displayName = 'Karthik A. (Son)';
      } else {
        displayName = 'Bharath';
      }
    }

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Header
            Row(
              children: [
                InkWell(
                  onTap: onOpenProfile,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: ClipOval(child: Image.asset('assets/images/logo.png', fit: BoxFit.cover)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: onOpenProfile,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Nominee Account', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                displayName,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.edit, color: Colors.white70, size: 12),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Profile',
                  onPressed: onOpenProfile,
                  icon: const Icon(Icons.account_circle_outlined, color: Colors.white70),
                ),
                IconButton(
                  tooltip: 'Logout',
                  onPressed: () => _logout(context),
                  icon: const Icon(Icons.logout, color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Dynamic Service Alert Icon
            () {
              final hasEmg = openCases.any((c) => c.isEmergency);
              final firstCase = openCases.first;
              final singleCase = openCases.length == 1;
              final sType = firstCase.serviceType;

              final Color themeColor = hasEmg
                  ? AppColors.red
                  : (sType == 'OP Service'
                      ? const Color(0xFF0284C7)
                      : (sType == 'IP Service'
                          ? const Color(0xFF7E22CE)
                          : (sType == 'Tele Consultation'
                              ? const Color(0xFFD97706)
                              : const Color(0xFF0D9488))));

              final IconData alertIcon = hasEmg
                  ? Icons.notifications_active_rounded
                  : (sType == 'OP Service'
                      ? Icons.local_hospital_outlined
                      : (sType == 'IP Service'
                          ? Icons.hotel_rounded
                          : (sType == 'Tele Consultation'
                              ? Icons.video_call_rounded
                              : Icons.handshake_outlined)));

              final String alertTitle = hasEmg
                  ? (singleCase ? 'Emergency Alert Active!' : '⚠️ ${openCases.length} Active Emergency Alerts!')
                  : (singleCase ? '$sType Active!' : '📋 ${openCases.length} Care Requests Active!');

              final String alertSubtitle = hasEmg
                  ? (singleCase
                      ? 'Emergency alert is live for ${nameFor(firstCase.beneficiaryId, firstCase.patientName)}'
                      : 'Emergency alerts are live for your linked family members')
                  : (singleCase
                      ? '$sType is in progress for ${nameFor(firstCase.beneficiaryId, firstCase.patientName)}'
                      : 'Care service requests are live for your linked family members');

              return Column(
                children: [
                  Center(
                    child: Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: themeColor.withOpacity(0.2),
                        border: Border.all(color: themeColor, width: 3),
                      ),
                      child: Center(
                        child: Icon(alertIcon, color: Colors.white, size: 36),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      alertTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      alertSubtitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ),
                ],
              );
            }(),
            const SizedBox(height: 20),
            // Active Care / Emergency Cards
            for (final c in openCases)
              _EmergencyCaseCard(
                sosCase: c,
                beneficiaryName: nameFor(c.beneficiaryId, c.patientName),
                beneficiaryPhone: phoneFor(c.beneficiaryId),
              ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

/// ── Past Case History Tab for Nominees ──
class _NomineeHistoryScreen extends StatefulWidget {
  final VoidCallback? onBackToHome;
  final Profile profile;
  const _NomineeHistoryScreen({this.onBackToHome, required this.profile});

  @override
  State<_NomineeHistoryScreen> createState() => _NomineeHistoryScreenState();
}

class _NomineeHistoryScreenState extends State<_NomineeHistoryScreen> {
  List<Map<String, dynamic>> _links = [];
  bool _loading = true;
  String _selectedFilter = 'All';
  final _filterOptions = const ['All', 'OP Service', 'IP Service', 'Emergency', 'Tele Consultation', 'Others'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final links = await SosService.myLinkedBeneficiaries();
      if (mounted) setState(() { _links = links; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _nameFor(String beneficiaryId, [String fallback = '']) {
    for (final l in _links) {
      if (l['beneficiary_id']?.toString() == beneficiaryId) {
        final ben = l['beneficiaries'];
        if (ben is Map) {
          final prof = ben['profiles'];
          if (prof is Map && prof['full_name'] != null && prof['full_name'].toString().isNotEmpty) {
            return prof['full_name'].toString();
          }
        }
      }
    }
    return fallback.isNotEmpty ? fallback : 'Family Member';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Case History & Records'),
        leading: BackButton(
          onPressed: () {
            if (widget.onBackToHome != null) {
              widget.onBackToHome!();
            } else if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: _loading
          ? const Center(child: AppProgressIndicator())
          : CaseStreamBuilder(
              stream: SosService.liveQueueStream(),
              initialData: SosService.cachedLiveQueue,
              builder: (context, snap) {
                final ids = _links
                    .map((l) => l['beneficiary_id']?.toString())
                    .where((id) => id != null && id.isNotEmpty)
                    .cast<String>()
                    .toList();

                final allCases = (snap.data ?? [])
                    .where((c) {
                      if (c.displayCaseNumber == 'REQ-2026-0001') return false;
                      if (ids.isEmpty) return false;
                      final cBen = c.beneficiaryId.trim();
                      return ids.any((id) => id == cBen || id.contains(cBen) || cBen.contains(id));
                    })
                    .toList()
                  ..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

                if (!snap.hasData && allCases.isEmpty) {
                  return const Center(child: AppProgressIndicator());
                }

                if (allCases.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history, size: 60, color: AppColors.border),
                        SizedBox(height: 10),
                        Text('No past case history yet',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy)),
                      ],
                    ),
                  );
                }

                final filteredCases = _selectedFilter == 'All'
                    ? allCases
                    : allCases.where((c) {
                        if (_selectedFilter == 'Emergency') return c.isEmergency;
                        return c.serviceType.trim().toLowerCase() == _selectedFilter.toLowerCase();
                      }).toList();

                return Column(
                  children: [
                    Container(
                      height: 48,
                      color: Colors.white,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemCount: _filterOptions.length,
                        itemBuilder: (ctx, idx) {
                          final f = _filterOptions[idx];
                          final isSel = f == _selectedFilter;
                          return ChoiceChip(
                            label: Text(
                              f,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                                color: isSel ? Colors.white : AppColors.navy,
                              ),
                            ),
                            selected: isSel,
                            selectedColor: AppColors.navy,
                            backgroundColor: const Color(0xFFF1F5F9),
                            showCheckmark: false,
                            side: BorderSide(color: isSel ? AppColors.navy : const Color(0xFFCBD5E1)),
                            onSelected: (_) => setState(() => _selectedFilter = f),
                          );
                        },
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: filteredCases.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.search_off_rounded, size: 48, color: AppColors.border),
                                    const SizedBox(height: 10),
                                    Text('No requests found under "$_selectedFilter"',
                                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.navy)),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
                                itemCount: filteredCases.length,
                                itemBuilder: (context, i) {
                                  final c = filteredCases[i];
                      final benDisplayName = _nameFor(c.beneficiaryId, c.beneficiaryName);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border.withOpacity(0.5)),
                              boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2))],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                     CircleAvatar(
                                       radius: 20,
                                       backgroundColor: !_isOpen(c.status)
                                           ? const Color(0xFFE8F5E9)
                                           : c.serviceType == 'OP Service'
                                               ? const Color(0xFFE0F2FE)
                                               : c.serviceType == 'IP Service'
                                                   ? const Color(0xFFF3E8FF)
                                                   : c.serviceType == 'Tele Consultation'
                                                       ? const Color(0xFFFEF3C7)
                                                       : c.serviceType == 'Others'
                                                           ? const Color(0xFFF1F5F9)
                                                           : const Color(0xFFFFEBEE),
                                       child: Icon(
                                         !_isOpen(c.status)
                                             ? Icons.check_circle_rounded
                                             : c.serviceType == 'OP Service'
                                                 ? Icons.local_hospital_outlined
                                                 : c.serviceType == 'IP Service'
                                                     ? Icons.hotel_rounded
                                                     : c.serviceType == 'Tele Consultation'
                                                         ? Icons.video_call_rounded
                                                         : c.serviceType == 'Others'
                                                             ? Icons.handshake_outlined
                                                             : Icons.emergency_rounded,
                                         color: !_isOpen(c.status)
                                             ? AppColors.green
                                             : c.serviceType == 'OP Service'
                                                 ? const Color(0xFF0284C7)
                                                 : c.serviceType == 'IP Service'
                                                     ? const Color(0xFF7E22CE)
                                                     : c.serviceType == 'Tele Consultation'
                                                         ? const Color(0xFFD97706)
                                                         : c.serviceType == 'Others'
                                                             ? const Color(0xFF475569)
                                                             : AppColors.red,
                                         size: 20,
                                       ),
                                     ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                           Wrap(
                                             crossAxisAlignment: WrapCrossAlignment.center,
                                             spacing: 6,
                                             runSpacing: 3,
                                             children: [
                                               Text(c.displayCaseNumber, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                               ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                                             ],
                                           ),
                                           const SizedBox(height: 2),
                                           Text('Beneficiary: $benDisplayName',
                                               style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.navy)),
                                           if (c.beneficiaryPhone.isNotEmpty && c.beneficiaryPhone != '—')
                                             Text('Phone: ${c.beneficiaryPhone}',
                                                 style: const TextStyle(fontSize: 11, color: AppColors.navy, fontWeight: FontWeight.w600)),
                                           Text(DateFormat('dd MMM yyyy · hh:mm a').format(c.triggeredAt),
                                               style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                                         ],
                                       ),
                                     ),
                                     const SizedBox(width: 8),
                                     Column(
                                       crossAxisAlignment: CrossAxisAlignment.end,
                                       mainAxisSize: MainAxisSize.min,
                                       children: [
                                         StatusChip(status: c.status),
                                         if (c.beneficiaryPhone.isNotEmpty && c.beneficiaryPhone != '—') ...[
                                           const SizedBox(height: 4),
                                           InkWell(
                                             onTap: () => launchUrl(Uri.parse('tel:${c.beneficiaryPhone}')),
                                             borderRadius: BorderRadius.circular(6),
                                             child: Container(
                                               padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                               decoration: BoxDecoration(
                                                 color: const Color(0xFFDCFCE7),
                                                 borderRadius: BorderRadius.circular(6),
                                                 border: Border.all(color: const Color(0xFF86EFAC), width: 0.8),
                                               ),
                                               child: const Row(
                                                 mainAxisSize: MainAxisSize.min,
                                                 children: [
                                                   Icon(Icons.phone, size: 11, color: Color(0xFF15803D)),
                                                   SizedBox(width: 3),
                                                   Text('Call', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                                                 ],
                                               ),
                                             ),
                                           ),
                                         ],
                                       ],
                                     ),
                                   ],
                                 ),
                        if (c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          FutureBuilder<Profile?>(
                            future: AuthService.getProfileById(c.assignedVolunteerId!),
                            builder: (context, sProf) {
                              final execName = sProf.data?.fullName ?? c.raw['assigned_staff_name'] ?? 'Field Executive';
                              final execPhone = sProf.data?.phone ?? c.raw['assigned_staff_phone'] ?? '';
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF86EFAC)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF16A34A)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Assigned: $execName${execPhone.isNotEmpty ? " · $execPhone" : ""}',
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF14532D)),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (execPhone.isNotEmpty)
                                      GestureDetector(
                                        onTap: () => launchUrl(Uri.parse('tel:$execPhone')),
                                        child: const Text('Call', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ],
  );
},
),
);
}
}

void _logout(BuildContext context) async {
  if (!await logoutWithProgress(context)) return;
  if (context.mounted) {
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }
}
