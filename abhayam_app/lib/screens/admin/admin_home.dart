import '../../core/theme.dart';
import 'report_page.dart';
import 'report_email_settings.dart';
import 'admin_credentials_page.dart';
import '../field_beneficiary_screen.dart';
import '../../core/logout_progress.dart';
import 'package:flutter/foundation.dart';
import '../../core/case_stream_builder.dart';
import '../../core/async_ui.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/dashboard_back_scope.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/widgets.dart';
import '../login_screen.dart';
import '../case_detail_screen.dart';
import '../tele_consultation_screen.dart';
import '../other_services_screen.dart';
import '../secretary/secretary_home.dart';
import '../rating_feedback_page.dart';
import '../notifications_screen.dart';

/// A DB id looks like a UUID (real database row) — demo/phone ids don't, and
/// querying `.eq('id', <non-uuid>)` returns a 400, so we skip those.
final RegExp _uuidRe =
    RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
bool _isUuid(String s) => _uuidRe.hasMatch(s);

/// Reliable beneficiary-name lookup for the admin (cached per session).
final Map<String, String> _adminNameCache = {};
Future<String> _adminName(String id) async {
  if (id.isEmpty) return 'Beneficiary';
  if (_adminNameCache.containsKey(id)) return _adminNameCache[id]!;
  try {
    final p = await supa
        .from('profiles')
        .select('full_name')
        .eq('id', id)
        .maybeSingle();
    final name = (p?['full_name'] ?? 'Beneficiary').toString().trim();
    if (name.isNotEmpty && name.toLowerCase() != 'beneficiary') {
      _adminNameCache[id] = name;
      return name;
    }
  } catch (_) {}
  return 'Beneficiary';
}

/// ABHAYAM Admin — responsive web console (desktop / tablet / mobile).
/// Font: Calibri. Matches the uploaded admin mockups.
class AdminHome extends StatefulWidget {
  final Profile profile;
  const AdminHome({super.key, required this.profile});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _Palette {
  // Blue + Indigo theme (matches reference mockup)
  static const violet = Color(0xFF2E56E6); // Primary indigo-blue
  static const violetSoft = Color(0xFFEAF0FF); // Soft blue tint
  static const navy = Color(0xFF0F1B3D); // Dark ink (headings / avatar)
  static const tealDark = Color(0xFF1E3A8A); // Deep indigo
  static const red = Color(0xFFEF4E4E);
  static const redSoft = Color(0xFFFDECEC);
  static const blue = Color(0xFF3B82F6);
  static const blueSoft = Color(0xFFEAF2FE);
  static const green = Color(0xFF10B981);
  static const greenSoft = Color(0xFFE7F8F1);
  static const amber = Color(0xFFF59E0B);
  static const amberSoft = Color(0xFFFDF1D8);
  static const purple = Color(0xFF8B5CF6);
  static const purpleSoft = Color(0xFFF1ECFE);
  static const bg = Color(0xFFF6F8FC);
  static const text = Color(0xFF1E293B);
  static const muted = Color(0xFF64748B);
  static const border = Color(0xFFE7EBF2);
}

const _navItems = [
  (Icons.dashboard_rounded, 'Dashboard'),
  (Icons.groups_rounded, 'User Management'),
  (Icons.badge_rounded, 'Coordinator Management'),
  (Icons.directions_run_rounded, 'Field Executives'),
  (Icons.volunteer_activism_rounded, 'Volunteer Management'),
  (Icons.elderly_rounded, 'Beneficiaries'),
  (Icons.local_hospital_rounded, 'Hospital Management'),
  (Icons.notifications_active_rounded, 'Requests'),
  (Icons.video_call_rounded, 'Tele Consultation (Doctors)'),
  (Icons.medical_services_rounded, 'Other Services'),
  (Icons.receipt_long_rounded, 'Donations'),
  (Icons.bar_chart_rounded, 'Reports & Analytics'),
  (Icons.rate_review, 'Ratings & Reviews'),
  (Icons.email_outlined, 'Email Report Settings'),
  (Icons.contact_phone_rounded, 'Beneficiaries (Without Mobile Number)'),
  (Icons.admin_panel_settings_rounded, 'Admin Credentials'),
];

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;

  // data
  bool _loading = true;
  List<Map<String, dynamic>> _profiles = [];
  List<SosCase> _cases = [];
  double _collections = 0;
  int _volsOnDuty = 0;
  int _realBeneficiaries = 0;
  int _realVolunteers = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final futures = await Future.wait([
        supa.from('profiles').select('id, full_name, phone, role, is_active, created_at, photo_url').order('created_at', ascending: false).catchError((_) => []),
        supa.from('volunteers').select('id, volunteer_type').catchError((_) => []),
        supa.from('sos_cases').select().order('triggered_at', ascending: false).limit(30).catchError((_) => []),
        PaymentService.getPayments().catchError((_) => <Map<String, dynamic>>[]),
      ]);

      final profilesRes = futures[0];
      final volsRes = futures[1];
      final cases = futures[2];
      final pmts = futures[3] as List;

      List<Map<String, dynamic>> loadedProfiles = [];
      if (profilesRes is List && profilesRes.isNotEmpty) {
        loadedProfiles = List<Map<String, dynamic>>.from(
            profilesRes.map((e) => Map<String, dynamic>.from(e)))
            .where((p) {
              final name = (p['full_name'] ?? '').toString().trim();
              final phone = (p['phone'] ?? '').toString().trim();
              return name.isNotEmpty || phone.isNotEmpty;
            }).toList();
      }

      Map<String, String> volunteerTypes = {};
      if (volsRes is List) {
        for (final v in volsRes) {
          final key = (v['id'] ?? v['profile_id'])?.toString();
          if (key != null && v['volunteer_type'] != null) {
            volunteerTypes[key] = v['volunteer_type'].toString();
          }
        }
      }

      for (final p in loadedProfiles) {
        final pId = p['id']?.toString();
        if (pId != null && volunteerTypes.containsKey(pId)) {
          p['volunteer_type'] = volunteerTypes[pId];
        }
      }

      final allProfiles = <Map<String, dynamic>>[...loadedProfiles];
      if (!allProfiles.any((p) => p['role'] == 'admin')) {
        allProfiles.add({
          'id': 'super_admin_1',
          'full_name': 'Super Admin',
          'phone': '9111111111',
          'role': 'admin',
          'is_active': true,
        });
      }

      final loadedCases = (cases is List)
          ? (cases).map((e) => SosCase.fromJson(e)).toList()
          : <SosCase>[];

      double totalNet = 0;
      for (final p in pmts) {
        if (p is Map) {
          totalNet += (double.tryParse(p['amount'].toString()) ?? 0.0);
        }
      }

      final realBen =
          loadedProfiles.where((p) => p['role'] == 'beneficiary').length;
      final realExec = loadedProfiles
          .where((p) =>
              p['role'] == 'field_executive' ||
              p['role'] == 'field_exec' ||
              p['role'] == 'field_executive_volunteer')
          .length;
      final realVol = loadedProfiles
          .where((p) =>
              p['role'] == 'volunteer' ||
              p['role'] == 'field_executive_volunteer')
          .length;

      if (!mounted) return;
      setState(() {
        _profiles = allProfiles;
        _cases = loadedCases;
        _collections = totalNet;
        _realBeneficiaries = realBen;
        _realVolunteers = realVol;
        _volsOnDuty = realExec;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _nameOf(String id) {
    final p = _profiles.where((e) => e['id'] == id);
    return p.isEmpty ? 'Beneficiary' : (p.first['full_name'] ?? 'Beneficiary');
  }

  String _phoneOf(String id) {
    final p = _profiles.where((e) => e['id'] == id);
    return p.isEmpty ? '' : (p.first['phone'] ?? '');
  }

  int get _beneficiaryCount => _realBeneficiaries > 0
      ? _realBeneficiaries
      : _profiles.where((p) => p['role'] == 'beneficiary').length;
  int get _activeRequestsCount => _cases
      .where((c) => !['closed', 'discharged', 'cancelled', 'resolved'].contains(c.status.toLowerCase()))
      .length;
  int get _activeSos => _activeRequestsCount;
  int get _coordinatorsCount => _profiles
      .where((p) => p['role'] == 'secretary' || p['role'] == 'coordinator')
      .length;
  int get _volunteersCount => _realVolunteers > 0
      ? _realVolunteers
      : _profiles.where((p) {
          final r = (p['role'] ?? '').toString();
          final vt = (p['volunteer_type'] ?? '').toString();
          return (r == 'volunteer' || vt == 'part_time') && !r.contains('exec') && vt != 'salaried';
        }).length;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final w = MediaQuery.of(context).size.width;
    final isMobile = w < 600;
    final scale = isMobile ? 0.88 : (w >= 1100 ? 0.92 : 0.96);
    return DashboardBackScope(
      isHome: _tab == 0,
      onBackToHome: () => setState(() => _tab = 0),
      child: MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: Theme(
      data: base.copyWith(
        // Calibri across the whole admin console
        textTheme: base.textTheme.apply(
            fontFamily: 'Calibri',
            fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Arial', 'sans-serif'],
            bodyColor: _Palette.text,
            displayColor: _Palette.text),
        scaffoldBackgroundColor: _Palette.bg,
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 1100;
          final isMobile = c.maxWidth < 600;
          if (wide) {
            return Scaffold(
              backgroundColor: _Palette.bg,
              body: Row(children: [
                _Sidebar(
                  profile: widget.profile,
                  selected: _tab,
                  onSelect: (i) => setState(() => _tab = i),
                  onLogout: () => _logout(context),
                  activeSosCount: _activeSos,
                ),
                Expanded(child: _content(context, showMenu: false)),
              ]),
            );
          }
          return Scaffold(
            backgroundColor: _Palette.bg,
            drawer: Drawer(
              width: 270,
              child: _Sidebar(
                profile: widget.profile,
                selected: _tab,
                onSelect: (i) {
                  setState(() => _tab = i);
                  Navigator.pop(context);
                },
                onLogout: () => _logout(context),
                activeSosCount: _activeSos,
              ),
            ),
            body: _content(context, showMenu: true),
            bottomNavigationBar: isMobile ? _buildMobileBottomBar(context) : null,
          );
        },
      ),
    ),
    ),
    );
  }

  Widget _buildMobileBottomBar(BuildContext context) {
    return Container(
      height: 70,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _Palette.border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0C000000),
            blurRadius: 16,
            offset: Offset(0, -4),
          )
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _mobileNavItem(0, Icons.home_rounded, 'Dashboard'),
          _mobileNavItem(7, Icons.notifications_active_rounded, 'Requests', badgeCount: _activeRequestsCount),
          GestureDetector(
            onTap: () => _showGlobalAddDialog(context, onSaved: _load),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4B6BFF), Color(0xFF2E56E6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2E56E6).withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
            ),
          ),
          _mobileNavItem(1, Icons.groups_rounded, 'Users'),
          _mobileNavItem(11, Icons.bar_chart_rounded, 'Reports'),
        ],
      ),
    );
  }

  Widget _mobileNavItem(int tabIndex, IconData icon, String label, {int? badgeCount}) {
    final isSelected = _tab == tabIndex;
    return InkWell(
      onTap: () => setState(() => _tab = tabIndex),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                icon,
                size: 22,
                color: isSelected ? _Palette.violet : _Palette.muted,
              ),
              if (badgeCount != null && badgeCount > 0)
                Positioned(
                  top: -4,
                  right: -7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      badgeCount > 99 ? '99+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        height: 1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? (!kIsWeb ? FontWeight.w500 : FontWeight.bold) : FontWeight.w500,
              color: isSelected ? _Palette.violet : _Palette.muted,
            ),
          ),
        ],
      ),
    );
  }

  int _mobileTabIndex(int navIndex) {
    switch (navIndex) {
      case 0:
        return 0;
      case 1:
      case 2:
      case 3:
      case 4:
      case 5:
        return 1;
      case 6:
        return 2;
      case 7:
        return 3;
      case 9:
        return 4;
      default:
        return 0;
    }
  }

  int _mobileTabToNavIndex(int mobileIndex) {
    switch (mobileIndex) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 2:
        return 6;
      case 3:
        return 7;
      case 4:
        return 9;
      default:
        return 0;
    }
  }

  Widget _content(BuildContext context, {required bool showMenu}) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        if (showMenu)
          _TopBar(
              title: _navItems[_tab].$2,
              subtitle: _tabSubtitle(_tab),
              adminName: widget.profile.fullName,
              showMenu: showMenu,
              isDashboard: _tab == 0,
              onLogout: () => _logout(context),
              onSelectTab: (t) => setState(() => _tab = t)),
        Expanded(
          child: _loading && _profiles.isEmpty
              ? const Center(child: AppProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: AppTabStack(index: _tab, children: [
                    for (var i = 0; i < _navItems.length; i++) Builder(builder: (context) => _body(context, tab: i)),
                  ]),
                ),
        ),
      ]),
    );
  }

  String _tabSubtitle(int tab) {
    switch (tab) {
      case 0:
        return "Here's what's happening in ABHAYAM today.";
      case 1:
        return 'Manage all registered members & system accounts';
      case 2:
        return 'Manage and assign regional emergency coordinators';
      case 3:
        return 'Active field executives on emergency dispatch';
      case 4:
        return 'Registered community volunteers and helpers';
      case 5:
        return 'Senior citizens registered for Abhayam care';
      case 6:
        return 'Partner hospitals & emergency dispatch centers';
      case 7:
        return 'All live and historical care & service requests across network';
      case 8:
        return 'Create doctor logins, manage credentials & live video consultations';
      case 9:
        return 'Medicine delivery, home nurse, wheelchair & elder care assistance';
      case 10:
        return 'Real-time donation overview & transaction history';
      case 11:
        return 'Network stats, response times & hospital distributions';
      case 12:
        return 'Beneficiary and family feedback and rating audit';
      case 13:
        return 'Management recipients and daily / weekly email reports';
      case 14:
        return 'Field-registered senior citizens without phone / Add mobile number';
      case 15:
        return 'Create, edit and manage administrator access usernames and passwords';
      default:
        return '';
    }
  }

  Widget _body(BuildContext context, {required int tab}) {
    return CaseStreamBuilder(
      stream: SosService.liveQueueStream(),
      initialData: SosService.cachedLiveQueue,
      builder: (context, snap) {
        final cases = snap.data ?? [];
        final emergencyCases = cases.where((c) => c.isAssignableCase).toList();
        final allActiveRequestsCount = cases
            .where((c) => !['closed', 'discharged', 'cancelled', 'resolved'].contains(c.status.toLowerCase()))
            .length;

        switch (tab) {
          case 1:
            return _UserDirectory(profiles: _profiles, initialFilter: 'all', onRefresh: _load);
          case 2:
            return _UserDirectory(
              profiles: _profiles,
              initialFilter: 'secretary',
              titleOverride: 'Coordinator Management',
              subtitleOverride: 'Manage and assign regional emergency coordinators',
              onRefresh: _load,
            );
          case 3:
            return _UserDirectory(
              profiles: _profiles,
              initialFilter: 'field_exec',
              titleOverride: 'Field Executives',
              subtitleOverride: 'Active field executives on emergency dispatch and ground duty',
              onRefresh: _load,
            );
          case 4:
            return _UserDirectory(
              profiles: _profiles,
              initialFilter: 'volunteer',
              titleOverride: 'Volunteer Management',
              subtitleOverride: 'Registered community volunteers and helpers',
              onRefresh: _load,
            );
          case 5:
            return _UserDirectory(
              profiles: _profiles,
              initialFilter: 'beneficiary',
              titleOverride: 'Beneficiary Directory',
              subtitleOverride: 'Senior citizens registered for Abhayam care',
              onRefresh: _load,
            );
          case 6:
            return const _HospitalManagementPage();
          case 7:
            return _CasesList(cases: emergencyCases, nameOf: _nameOf, phoneOf: _phoneOf);
          case 8:
            return TeleConsultationTab(profile: widget.profile, isCoordinator: false);
          case 9:
            return OtherServicesTab(profile: widget.profile, isCoordinator: false);
          case 10:
            return _PaymentsPage(collections: _collections);
          case 11:
            return ReportPage(
              onOpenEmailSettings: () => setState(() => _tab = 13),
            );
          case 12:
            return const RatingFeedbackPage();
          case 13:
            return ReportEmailSettingsPage(
              showBack: true,
              onBackToReports: () => setState(() => _tab = 11),
            );
          case 14:
            return FieldBeneficiaryScreen(manage: true, profile: widget.profile);
          case 15:
            return AdminCredentialsPage(profile: widget.profile);
          default:
            return _Dashboard(
              adminName: widget.profile.fullName,
              activeRequests: allActiveRequestsCount,
              beneficiaries: _beneficiaryCount,
              coordinators: _coordinatorsCount,
              volsOnDuty: _volsOnDuty,
              volunteers: _volunteersCount,
              collections: _collections,
              cases: cases,
              nameOf: _nameOf,
              phoneOf: _phoneOf,
              recent: _profiles.take(4).toList(),
              onNav: (i) => setState(() => _tab = i),
            );
        }
      },
    );
  }

  Future<void> _logout(BuildContext context) async {
    ScaffoldMessenger.of(context).clearSnackBars();
    if (!await logoutWithProgress(context)) return;
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }
}

// ─────────────────────────── SIDEBAR ───────────────────────────
class _Sidebar extends StatelessWidget {
  final Profile profile;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onLogout;
  final int? activeSosCount;

  const _Sidebar({
    required this.profile,
    required this.selected,
    required this.onSelect,
    required this.onLogout,
    this.activeSosCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 272,
      decoration: BoxDecoration(
        color: AppColors.navy,
        border: Border(
          right: BorderSide(color: Colors.white.withOpacity(0.08), width: 1),
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 16, offset: Offset(2, 0)),
        ],
      ),
      child: SafeArea(
        child: Column(children: [
          // Header: Profile & Status (Matches Coordinator sidebar)
          InkWell(
            onTap: () => _showAdminProfileSheet(
              context,
              adminName: profile.fullName,
              onLogout: onLogout,
              onSelectTab: onSelect,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.white.withOpacity(0.08)),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(1),
                      child: ClipOval(
                        child: Text(
                          (profile.fullName.trim().isNotEmpty
                                  ? profile.fullName.trim()[0]
                                  : 'A')
                              .toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'ADMINISTRATOR',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 9.5,
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                profile.fullName
                                    .replaceAll(RegExp(r'\s*\(.*?\)'), '')
                                    .trim(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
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
                ],
              ),
            ),
          ),

          // Navigation items list
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              itemCount: 16,
              itemBuilder: (context, idx) {
                const order = [0, 1, 2, 3, 4, 5, 14, 15, 6, 7, 8, 9, 10, 11, 12, 13];
                final i = order[idx];
                final active = selected == i;
                final isSectionHeader = i == 0 || i == 1 || i == 7 || i == 10;
                String? sectionTitle;
                if (i == 0) sectionTitle = 'MAIN OVERVIEW';
                if (i == 1) sectionTitle = 'DIRECTORY & ROLES';
                if (i == 7) sectionTitle = 'SERVICES & ASSISTANCE';
                if (i == 10) sectionTitle = 'FINANCE & INSIGHTS';

                final isRequestsTab = i == 7;
                final badge = isRequestsTab && (activeSosCount ?? 0) > 0
                    ? activeSosCount
                    : null;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isSectionHeader && sectionTitle != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                        child: Text(
                          sectionTitle,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.1,
                            color: Colors.white38,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onSelect(i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: active
                                  ? Colors.white.withOpacity(0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: active
                                  ? Border.all(
                                      color: AppColors.gold.withOpacity(0.45),
                                      width: 1,
                                    )
                                  : Border.all(color: Colors.transparent),
                            ),
                            child: Row(children: [
                              Icon(
                                _navItems[i].$1,
                                size: 19,
                                color: active ? AppColors.gold : Colors.white70,
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Text(
                                  _navItems[i].$2,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: active ? Colors.white : Colors.white70,
                                  ),
                                ),
                              ),
                              if (badge != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: AppColors.red,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$badge',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              else if (active)
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: AppColors.gold,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // Bottom Action: Sign Out Console
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.08)),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onLogout,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.1)),
                ),
                child: const Row(children: [
                  Icon(Icons.logout_rounded, size: 18, color: Colors.white70),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sign Out Console',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────── ADMIN PROFILE SHEET ───────────────────────────
void _showAdminProfileSheet(
  BuildContext context, {
  required String adminName,
  required VoidCallback? onLogout,
  required ValueChanged<int>? onSelectTab,
}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _Palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            CircleAvatar(
              radius: 36,
              backgroundColor: _Palette.navy,
              child: Text(
                adminName.isNotEmpty ? adminName[0].toUpperCase() : 'A',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                  fontSize: 28,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              adminName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                color: _Palette.navy,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: _Palette.violetSoft,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _Palette.violet.withValues(alpha: 0.2)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_user_rounded, size: 14, color: _Palette.violet),
                  SizedBox(width: 6),
                  Text(
                    'Super Administrator',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                      color: _Palette.violet,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Divider(color: _Palette.border, height: 1),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _Palette.blueSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.notifications_active_rounded, color: _Palette.blue, size: 20),
              ),
              title: const Text('Notifications & Alerts', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14)),
              subtitle: const Text('View emergency push notifications & alerts', style: TextStyle(fontSize: 12, color: _Palette.muted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: _Palette.muted),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _Palette.violetSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.groups_rounded, color: _Palette.violet, size: 20),
              ),
              title: const Text('User Management', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14)),
              subtitle: const Text('Manage coordinators, field executives, volunteers & beneficiaries', style: TextStyle(fontSize: 12, color: _Palette.muted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: _Palette.muted),
              onTap: () {
                Navigator.pop(ctx);
                onSelectTab?.call(1);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.admin_panel_settings_rounded, color: _Palette.blue, size: 20),
              ),
              title: const Text('Admin Credentials', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14)),
              subtitle: const Text('Create and manage administrator accounts and login passwords', style: TextStyle(fontSize: 12, color: _Palette.muted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: _Palette.muted),
              onTap: () {
                Navigator.pop(ctx);
                onSelectTab?.call(15);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _Palette.amberSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.receipt_long_rounded, color: _Palette.amber, size: 20),
              ),
              title: const Text('Emergency Requests Log', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14)),
              subtitle: const Text('Live emergency queue and active dispatches', style: TextStyle(fontSize: 12, color: _Palette.muted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: _Palette.muted),
              onTap: () {
                Navigator.pop(ctx);
                onSelectTab?.call(7);
              },
            ),
            const SizedBox(height: 6),
            const Divider(color: _Palette.border, height: 1),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _Palette.redSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.logout_rounded, color: _Palette.red, size: 20),
              ),
              title: const Text('Sign Out', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14, color: _Palette.red)),
              subtitle: const Text('Safely log out of your administrator account', style: TextStyle(fontSize: 12, color: _Palette.muted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: _Palette.muted),
              onTap: () {
                Navigator.pop(ctx);
                onLogout?.call();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

// ─────────────────────────── TOP BAR ───────────────────────────
class _TopBar extends StatelessWidget {
  final String title, subtitle, adminName;
  final bool showMenu;
  final bool isDashboard;
  final VoidCallback? onLogout;
  final ValueChanged<int>? onSelectTab;
  const _TopBar(
      {required this.title,
      required this.subtitle,
      required this.adminName,
      required this.showMenu,
      required this.isDashboard,
      this.onLogout,
      this.onSelectTab});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isSmall = width < 650;
    final displayName = adminName.toLowerCase().contains('super')
        ? 'Admin'
        : adminName.split(' ').first;

    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: isSmall ? 12 : 22, vertical: isSmall ? 8 : 14),
      child: Row(children: [
        if (showMenu)
          IconButton(
            icon: const Icon(Icons.menu_rounded, color: _Palette.navy),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                    fontFamily: 'Calibri',
                    fontSize: isSmall ? 16.5 : 20,
                    fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                    color: _Palette.navy),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (!isSmall && subtitle.isNotEmpty && !isDashboard)
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12, color: _Palette.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        if (!isSmall) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _Palette.border)),
            child: const Row(children: [
              Icon(Icons.calendar_today_rounded, size: 15, color: _Palette.violet),
              SizedBox(width: 8),
              Text('Today',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                      color: _Palette.text)),
            ]),
          ),
          const SizedBox(width: 14),
        ],
        // notification bell with dot
        StreamBuilder<List<AppNotification>>(
          stream: NotificationService.stream(),
          builder: (context, snap) {
            final unreadCount = (snap.data ?? []).where((n) => !n.isRead).length;
            final hasUnread = unreadCount > 0;
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                  );
                },
                child: Material(
                  color: Colors.transparent,
                  shape: const CircleBorder(),
                  child: Stack(clipBehavior: Clip.none, children: [
                    Container(
                      width: isSmall ? 36 : 42,
                      height: isSmall ? 36 : 42,
                      decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: _Palette.border)),
                      child: Icon(Icons.notifications_none_rounded,
                          color: _Palette.navy, size: isSmall ? 18 : 20),
                    ),
                    if (hasUnread)
                      Positioned(
                        right: 4,
                        top: 4,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                              color: _Palette.red, shape: BoxShape.circle),
                        ),
                      ),
                  ]),
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 10),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showAdminProfileSheet(
              context,
              adminName: adminName,
              onLogout: onLogout,
              onSelectTab: onSelectTab,
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                        radius: isSmall ? 16 : 20,
                        backgroundColor: _Palette.navy,
                        child: Text(
                          adminName.isNotEmpty ? adminName[0].toUpperCase() : 'A',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                              fontSize: isSmall ? 12 : 14),
                        )),
                    if (!isSmall) ...[
                      const SizedBox(width: 8),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(adminName.isNotEmpty ? adminName : 'Administrator',
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                                    color: _Palette.navy)),
                            const Text('Super Admin',
                                style: TextStyle(fontSize: 11, color: _Palette.muted)),
                          ]),
                      const Icon(Icons.keyboard_arrow_down_rounded, color: _Palette.muted),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // logout button
        Container(
          width: isSmall ? 38 : 44,
          height: isSmall ? 38 : 44,
          decoration: BoxDecoration(
              color: _Palette.redSoft,
              borderRadius: BorderRadius.circular(12)),
          child: IconButton(
            tooltip: 'Sign out',
            icon: Icon(Icons.logout_rounded,
                color: _Palette.red, size: isSmall ? 18 : 20),
            onPressed: onLogout,
          ),
        ),
      ]),
    );
  }
}

// Modern smooth spline area chart for Monthly Overview
class _MiniChartPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..strokeWidth = 1.2;
    for (int i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    void drawSpline(List<double> pts, Color color) {
      if (pts.isEmpty) return;
      final path = Path();
      final fill = Path();

      const firstX = 0.0;
      final firstY = size.height * (1 - pts[0]);
      path.moveTo(firstX, firstY);
      fill.moveTo(firstX, size.height);
      fill.lineTo(firstX, firstY);

      for (int i = 0; i < pts.length - 1; i++) {
        final x1 = size.width * i / (pts.length - 1);
        final y1 = size.height * (1 - pts[i]);
        final x2 = size.width * (i + 1) / (pts.length - 1);
        final y2 = size.height * (1 - pts[i + 1]);

        final cx1 = x1 + (x2 - x1) / 2;
        final cy1 = y1;
        final cx2 = x1 + (x2 - x1) / 2;
        final cy2 = y2;

        path.cubicTo(cx1, cy1, cx2, cy2, x2, y2);
        fill.cubicTo(cx1, cy1, cx2, cy2, x2, y2);
      }

      fill.lineTo(size.width, size.height);
      fill.close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.16),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawPath(fill, fillPaint);

      final strokePaint = Paint()
        ..color = color
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, strokePaint);

      final nodeDot = Paint()..color = color;
      final nodeInner = Paint()..color = Colors.white;
      for (int i = 0; i < pts.length; i++) {
        final x = size.width * i / (pts.length - 1);
        final y = size.height * (1 - pts[i]);
        canvas.drawCircle(Offset(x, y), 4, nodeDot);
        canvas.drawCircle(Offset(x, y), 2.2, nodeInner);
      }
    }

    drawSpline([.45, .62, .48, .75, .65, .82], _MiniChartPainter._red);
    drawSpline([.28, .38, .30, .45, .38, .52], _MiniChartPainter._blue);
    drawSpline([.15, .20, .14, .25, .18, .28], _MiniChartPainter._amber);
  }

  static const _red = Color(0xFFEF4444);
  static const _blue = Color(0xFF3B82F6);
  static const _amber = Color(0xFFF59E0B);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────── DASHBOARD ───────────────────────────
// Smooth cubic spline sparkline for stat cards with glowing tip
class _SparkPainter extends CustomPainter {
  final Color color;
  _SparkPainter(this.color);
  static const _pts = [0.28, 0.52, 0.35, 0.65, 0.45, 0.72, 0.60, 0.88];

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final fill = Path();

    const firstX = 0.0;
    final firstY = size.height * (1 - _pts[0]);
    path.moveTo(firstX, firstY);
    fill.moveTo(firstX, size.height);
    fill.lineTo(firstX, firstY);

    for (int k = 0; k < _pts.length - 1; k++) {
      final x1 = size.width * k / (_pts.length - 1);
      final y1 = size.height * (1 - _pts[k]);
      final x2 = size.width * (k + 1) / (_pts.length - 1);
      final y2 = size.height * (1 - _pts[k + 1]);

      final cx1 = x1 + (x2 - x1) / 2;
      final cy1 = y1;
      final cx2 = x1 + (x2 - x1) / 2;
      final cy2 = y2;

      path.cubicTo(cx1, cy1, cx2, cy2, x2, y2);
      fill.cubicTo(cx1, cy1, cx2, cy2, x2, y2);
    }

    fill.lineTo(size.width, size.height);
    fill.close();

    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .24), color.withValues(alpha: .0)],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final lastX = size.width;
    final lastY = size.height * (1 - _pts.last);
    canvas.drawCircle(Offset(lastX, lastY), 3.5, Paint()..color = color);
    canvas.drawCircle(Offset(lastX, lastY), 1.8, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Dashboard extends StatelessWidget {
  final String adminName;
  final int activeRequests, beneficiaries, coordinators, volsOnDuty, volunteers;
  final double collections;
  final List<SosCase> cases;
  final String Function(String) nameOf;
  final String Function(String) phoneOf;
  final List<Map<String, dynamic>> recent;
  final ValueChanged<int> onNav;
  const _Dashboard({
    required this.adminName,
    required this.activeRequests,
    required this.beneficiaries,
    required this.coordinators,
    required this.volsOnDuty,
    required this.volunteers,
    required this.collections,
    required this.cases,
    required this.nameOf,
    required this.phoneOf,
    required this.recent,
    required this.onNav,
  });

  static String _ago(DateTime t) =>
      DateFormat('dd MMM · hh:mm a').format(t);

  static const List<BoxShadow> _soft = [
    BoxShadow(color: Color(0x120F1B3D), blurRadius: 24, offset: Offset(0, 10)),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF7F9FD), Color(0xFFEDF1F9)],
        ),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final pad = w < 600 ? 14.0 : (w < 1100 ? 20.0 : 26.0);
        final gap = w < 600 ? 14.0 : 18.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(pad, 6, pad, 34),
          children: [
            _hero(context, w),
            SizedBox(height: gap),
            _statGrid(w),
            SizedBox(height: gap),
            if (w >= 950)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: _alertFeed(context)),
                const SizedBox(width: 18),
                Expanded(flex: 2, child: _sidePanels(context)),
              ])
            else ...[
              _alertFeed(context),
              const SizedBox(height: 16),
              _sidePanels(context),
            ],
            const SizedBox(height: 18),
            _monthlyOverview(w),
            const SizedBox(height: 20),
            const Divider(color: _Palette.border, height: 1),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text.rich(
                    const TextSpan(children: [
                      TextSpan(text: '© 2026 '),
                      TextSpan(
                          text: 'Abhayam Admin',
                          style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
                      TextSpan(text: '. All rights reserved.'),
                    ]),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _Palette.muted, fontSize: 12),
                  ),
                ),
                const Text('v2.1.0',
                    style: TextStyle(color: _Palette.muted, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 8),
          ],
        );
      }),
    );
  }

  Widget _buildStatPill({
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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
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

  Widget _hero(BuildContext context, double w) {
    final small = w < 700;
    final today = DateFormat('EEEE, d MMMM yyyy').format(DateTime.now());
    final display = adminName.toLowerCase().contains('super')
        ? 'Admin'
        : adminName.split(' ').first;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(small ? 14 : 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.navy, Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.18),
            blurRadius: 14,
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
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                      ),
                      child: const Icon(Icons.space_dashboard_rounded, color: AppColors.gold, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Welcome back, $display 👋',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: small ? 18 : 22,
                              fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            small
                                ? 'Real-time Operations & Emergency Response'
                                : 'Abhayam Command Center • Real-time emergency & field operations overview',
                            maxLines: 2,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: small ? 11.5 : 12,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (!small)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today_rounded, size: 12, color: Colors.white70),
                          const SizedBox(width: 6),
                          Text(
                            today,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    // notification bell with live dot
                    StreamBuilder<List<AppNotification>>(
                      stream: NotificationService.stream(),
                      builder: (context, snap) {
                        final unread = (!snap.hasError && snap.hasData)
                            ? snap.data!.where((n) => !n.isRead).length
                            : 0;
                        final hasUnread = unread > 0;
                        return MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                              );
                            },
                            child: Material(
                              color: Colors.transparent,
                              shape: const CircleBorder(),
                              child: Stack(clipBehavior: Clip.none, children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                  ),
                                  child: const Icon(Icons.notifications_none_rounded,
                                      color: Colors.white, size: 19),
                                ),
                                if (hasUnread)
                                  Positioned(
                                    right: 4,
                                    top: 4,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                          color: _Palette.red, shape: BoxShape.circle),
                                    ),
                                  ),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 10),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _showAdminProfileSheet(
                          context,
                          adminName: adminName,
                          onLogout: () async {
                            if (!await logoutWithProgress(context)) return;
                            if (!context.mounted) return;
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                              (_) => false,
                            );
                          },
                          onSelectTab: onNav,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          child: Stack(clipBehavior: Clip.none, children: [
                            CircleAvatar(
                              radius: 19,
                              backgroundColor: AppColors.gold,
                              child: Text(
                                adminName.isNotEmpty ? adminName[0].toUpperCase() : 'A',
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  color: _Palette.green,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.navy, width: 2),
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6.5,
                        height: 6.5,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Text(
                        'Live Ops',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                _buildStatPill(
                  icon: Icons.notifications_active_rounded,
                  label: 'Active Req',
                  count: '$activeRequests',
                  color: activeRequests > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                  onTap: () => onNav(7),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.groups_rounded,
                  label: 'Beneficiaries',
                  count: '$beneficiaries',
                  color: const Color(0xFF38BDF8),
                  onTap: () => onNav(5),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.badge_rounded,
                  label: 'Coordinators',
                  count: '$coordinators',
                  color: const Color(0xFFA855F7),
                  onTap: () => onNav(2),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.directions_run_rounded,
                  label: 'Field Execs',
                  count: '$volsOnDuty',
                  color: const Color(0xFF10B981),
                  onTap: () => onNav(3),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.volunteer_activism_rounded,
                  label: 'Volunteers',
                  count: '$volunteers',
                  color: const Color(0xFF0EA5E9),
                  onTap: () => onNav(4),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  icon: Icons.currency_rupee_rounded,
                  label: 'Collections',
                  count: '₹${collections.toInt()}',
                  color: AppColors.gold,
                  onTap: () => onNav(10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statGrid(double w) {
    final cols = w >= 1150 ? 6 : (w >= 700 ? 3 : 2);
    final gap = w < 560 ? 10.0 : 14.0;
    final ratio = cols >= 6 ? 1.05 : (cols >= 4 ? 1.25 : (w < 500 ? 1.05 : 1.25));
    return GridView.count(
      crossAxisCount: cols,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: gap,
      crossAxisSpacing: gap,
      childAspectRatio: ratio,
      children: [
        _statCard('Active Requests', 'Pending & ongoing care', '$activeRequests',
            'Live Req', _Palette.red, _Palette.redSoft,
            Icons.notifications_active_rounded, () => onNav(7)),
        _statCard('Total Beneficiaries', 'Beneficiaries registered',
            '$beneficiaries', 'Enrolled', _Palette.blue, _Palette.blueSoft,
            Icons.groups_rounded, () => onNav(5)),
        _statCard('Coordinators', 'Emergency control team',
            '$coordinators', 'Control', _Palette.violet, _Palette.violetSoft,
            Icons.badge_rounded, () => onNav(2)),
        _statCard('Field Executives', 'Active field team on duty',
            '$volsOnDuty', 'On Duty', _Palette.green, _Palette.greenSoft,
            Icons.directions_run_rounded, () => onNav(3)),
        _statCard('Volunteers', 'Community volunteers',
            '$volunteers', 'Community', const Color(0xFF0EA5E9), const Color(0xFFE0F2FE),
            Icons.volunteer_activism_rounded, () => onNav(4)),
        _statCard('Total Collections', 'Donations & helplines',
            '₹${collections.toInt()}', 'Funded', _Palette.amber,
            _Palette.amberSoft, Icons.account_balance_wallet_rounded,
            () => onNav(10)),
      ],
    );
  }

  Widget _statCard(String title, String sub, String value, String tag,
      Color color, Color soft, IconData icon, [VoidCallback? onTap]) {
    final dark = Color.lerp(color, Colors.black, 0.22)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _Palette.border, width: 1.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0C0F1B3D),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color, dark],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .35),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: Colors.white, size: 20),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: color.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          tag,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: _Palette.navy,
                    letterSpacing: -0.5,
                    height: 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: _Palette.text,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: _Palette.muted),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 26,
                child: CustomPaint(painter: _SparkPainter(color)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glass({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _Palette.border, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0C0F1B3D),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: child,
      );

  Widget _panelHeader(IconData icon, Color color, Color soft, String title,
      [VoidCallback? viewAll, String? subtitle, Widget? badge]) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color, Color.lerp(color, Colors.black, 0.2)!],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: _Palette.navy,
                          ),
                        ),
                        if (badge != null) badge,
                      ],
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: _Palette.muted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (viewAll != null) ...[
          const SizedBox(width: 8),
          _viewAll(viewAll),
        ],
      ],
    );
  }

  Widget _viewAll(VoidCallback tap) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: tap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
            decoration: BoxDecoration(
              color: _Palette.violetSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _Palette.violet.withValues(alpha: 0.2)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'View All',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _Palette.violet,
                  ),
                ),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward_rounded, size: 13, color: _Palette.violet),
              ],
            ),
          ),
        ),
      );

  Widget _alertFeed(BuildContext context) {
    final feed = cases.take(6).toList();
    final liveBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _Palette.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _Palette.red.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: _Palette.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          const Text(
            'LIVE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: _Palette.red,
            ),
          ),
        ],
      ),
    );

    return _glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _panelHeader(
            Icons.notifications_active_rounded,
            _Palette.red,
            _Palette.redSoft,
            'Live Requests & Alert Feed',
            () => onNav(7),
            'Real-time incoming requests & dispatch calls',
            liveBadge,
          ),
          const SizedBox(height: 16),
          if (feed.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No active requests recorded.',
                  style: TextStyle(color: _Palette.muted, fontSize: 13),
                ),
              ),
            ),
          for (final c in feed) _feedRow(context, c),
        ],
      ),
    );
  }

  Widget _feedRow(BuildContext context, SosCase c) {
    final statusLower = c.status.toLowerCase();
    final isTriggered = statusLower == 'triggered';
    final isEnRoute = statusLower == 'volunteer_assigned' || statusLower == 'in_progress';
    final isHospital = statusLower == 'reached_hospital';

    final statusColor = isTriggered
        ? const Color(0xFFEF4444)
        : (isEnRoute
            ? const Color(0xFF8B5CF6)
            : (isHospital
                ? const Color(0xFF0284C7)
                : const Color(0xFF10B981)));

    final statusBg = isTriggered
        ? const Color(0xFFFEF2F2)
        : (isEnRoute
            ? const Color(0xFFF5F3FF)
            : (isHospital
                ? const Color(0xFFF0F9FF)
                : const Color(0xFFECFDF5)));

    final statusBorder = isTriggered
        ? const Color(0xFFFECACA)
        : (isEnRoute
            ? const Color(0xFFDDD6FE)
            : (isHospital
                ? const Color(0xFFBAE6FD)
                : const Color(0xFFA7F3D0)));

    final statusIcon = isTriggered
        ? Icons.warning_amber_rounded
        : (isEnRoute
            ? Icons.directions_run_rounded
            : (isHospital
                ? Icons.local_hospital_rounded
                : Icons.check_circle_rounded));

    final label = isTriggered
        ? (c.isEmergency ? 'EMERGENCY' : 'NEW REQUEST')
        : (c.status == 'volunteer_assigned'
            ? 'RESPONDER EN ROUTE'
            : (c.status == 'reached_hospital'
                ? 'AT HOSPITAL'
                : c.status.replaceAll('_', ' ').toUpperCase()));

    final rawStaff = c.raw['assigned_staff_name']?.toString().trim();
    String assignedStaffName = '';
    if (rawStaff != null && rawStaff.isNotEmpty && rawStaff.toLowerCase() != 'null') {
      assignedStaffName = rawStaff;
    } else if (c.assignedVolunteerId != null && c.assignedVolunteerId!.isNotEmpty) {
      final vName = nameOf(c.assignedVolunteerId!).trim();
      if (vName.isNotEmpty && vName.toLowerCase() != 'unassigned') {
        assignedStaffName = vName;
      }
    }
    if (assignedStaffName.isEmpty) {
      final creatorName = c.raw['created_by_name']?.toString().trim() ?? '';
      final creatorRole = (c.raw['created_by_role'] ?? '').toString().toLowerCase();
      final isFieldCreator = c.raw['is_created_by_field_exec'] == true ||
          creatorRole.contains('field') ||
          creatorRole.contains('volunteer');
      if (creatorName.isNotEmpty && isFieldCreator) {
        assignedStaffName = creatorName;
      }
    }

    final rawPhone = (phoneOf(c.beneficiaryId).isNotEmpty &&
            phoneOf(c.beneficiaryId).length >= 10 &&
            !phoneOf(c.beneficiaryId).toUpperCase().startsWith('BEN-'))
        ? phoneOf(c.beneficiaryId)
        : (c.beneficiaryPhone.isNotEmpty &&
                c.beneficiaryPhone != '—' &&
                !c.beneficiaryPhone.toUpperCase().startsWith('BEN-'))
            ? c.beneficiaryPhone
            : '';
    final hasValidMobile = rawPhone.isNotEmpty;
    final benMobile = rawPhone;

    // Resolve beneficiary name from multiple sources with high fidelity
    String resolvedBenName = '';
    final nFromMap = nameOf(c.beneficiaryId).trim();
    if (nFromMap.isNotEmpty && nFromMap.toLowerCase() != 'beneficiary' && nFromMap.toLowerCase() != 'unknown') {
      resolvedBenName = nFromMap;
    } else if (c.beneficiaryName.isNotEmpty && c.beneficiaryName.toLowerCase() != 'beneficiary' && c.beneficiaryName.toLowerCase() != 'beneficiary member') {
      resolvedBenName = c.beneficiaryName;
    } else if (c.patientName.isNotEmpty && c.patientName.toLowerCase() != 'beneficiary') {
      resolvedBenName = c.patientName;
    } else {
      resolvedBenName = nFromMap.isNotEmpty ? nFromMap : (c.beneficiaryName.isNotEmpty ? c.beneficiaryName : 'Beneficiary');
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: isTriggered ? const Color(0xFFFFF7F7) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isTriggered ? const Color(0xFFFED7D7) : _Palette.border,
          width: 1.1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F1B3D),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Row: Status Bar + Avatar + Beneficiary Name (Full Width) & Sub-row (Case # + Status Badge)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 4.5,
                      height: 42,
                      decoration: BoxDecoration(
                        color: statusColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: statusBorder),
                      ),
                      child: Icon(statusIcon, color: statusColor, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Line 1: Beneficiary Name - Has 100% of remaining width so it NEVER truncates
                          FutureBuilder<String>(
                            future: _adminName(c.beneficiaryId),
                            initialData: resolvedBenName,
                            builder: (context, s) {
                              final name = (s.data != null && s.data!.isNotEmpty && s.data != 'Beneficiary')
                                  ? s.data!
                                  : resolvedBenName;
                              return Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: _Palette.navy,
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 3.5),
                          // Line 2: Case Number + Status Badge together
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  c.displayCaseNumber,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: statusBg,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: statusBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(statusIcon, size: 10, color: statusColor),
                                    const SizedBox(width: 3.5),
                                    Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.bold,
                                        color: statusColor,
                                      ),
                                    ),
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
                const SizedBox(height: 8),
                // Middle Section: Full-width Wrap for Beneficiary ID, Mobile / No Mobile, Field Executive
                Padding(
                  padding: const EdgeInsets.only(left: 12.5),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (c.beneficiaryCode.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _Palette.navy.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: _Palette.navy.withValues(alpha: 0.2), width: 0.8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.qr_code_2_rounded, size: 11, color: _Palette.navy),
                              const SizedBox(width: 3),
                              Text(
                                c.beneficiaryCode,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: _Palette.navy,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (hasValidMobile) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.phone_rounded, size: 11, color: _Palette.muted),
                              const SizedBox(width: 4),
                              Text(
                                benMobile,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _Palette.muted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                              Text(
                                'No Mobile',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (assignedStaffName.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFA7F3D0), width: 0.8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.person_pin_circle_rounded, size: 12, color: Color(0xFF059669)),
                              const SizedBox(width: 4),
                              Text(
                                'Assigned: $assignedStaffName',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                // Bottom Row: Timestamp (aligned right)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Icon(Icons.schedule_rounded, size: 11, color: _Palette.muted),
                    const SizedBox(width: 4),
                    Text(
                      _ago(c.triggeredAt),
                      style: const TextStyle(fontSize: 10.5, color: _Palette.muted),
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

  Widget _sidePanels(BuildContext context) {
    return Column(
      children: [
        _glass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _panelHeader(
                Icons.bolt_rounded,
                _Palette.violet,
                _Palette.violetSoft,
                'Quick Operations',
                null,
                'Direct command shortcuts & team management',
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _quickOp(
                      Icons.badge_rounded,
                      _Palette.blue,
                      'Coordinators',
                      'Control dispatchers',
                      '$coordinators Active',
                      () => onNav(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _quickOp(
                      Icons.directions_run_rounded,
                      _Palette.green,
                      'Field Executives',
                      'Field care team',
                      '$volsOnDuty On Duty',
                      () => onNav(3),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _quickOp(
                      Icons.volunteer_activism_rounded,
                      _Palette.violet,
                      'Volunteers',
                      'Community helpers',
                      '$volunteers Enrolled',
                      () => onNav(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _quickOp(
                      Icons.elderly_rounded,
                      const Color(0xFF0284C7),
                      'Beneficiaries',
                      'Senior citizens',
                      '$beneficiaries Seniors',
                      () => onNav(5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _quickOp(
                      Icons.account_balance_wallet_rounded,
                      _Palette.amber,
                      'Payments',
                      'Donation audits',
                      '₹${collections.toInt()} Total',
                      () => onNav(10),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _quickOp(
                      Icons.star_rounded,
                      const Color(0xFFEC4899),
                      'Reviews & Ratings',
                      'Service feedback',
                      'Quality Logs',
                      () => onNav(12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _glass(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _panelHeader(
                Icons.people_alt_rounded,
                _Palette.blue,
                _Palette.blueSoft,
                'Recent Accounts',
                () => onNav(1),
                'Newly enrolled beneficiaries & personnel',
              ),
              const SizedBox(height: 12),
              for (final p in recent) _recentRow(context, p),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickOp(
    IconData icon,
    Color color,
    String label,
    String subtitle,
    String stat,
    VoidCallback tap,
  ) {
    final dark = Color.lerp(color, Colors.black, 0.22)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _Palette.border, width: 1.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0C0F1B3D),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [color, dark],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .35),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: Colors.white, size: 20),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.arrow_outward_rounded, size: 14, color: color),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: _Palette.navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: _Palette.muted),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  stat,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentRow(BuildContext context, Map<String, dynamic> p) {
    final name = p['full_name'] ?? 'User';
    final role = (p['role'] ?? '').toString();
    final roleStr = _roleLabel(role);
    final isBeneficiary = role == 'beneficiary';
    final isFE = role == 'field_executive' || role.contains('field');
    final isCoord = role == 'secretary' || role.contains('coord');
    final roleColor = isBeneficiary
        ? const Color(0xFF0284C7)
        : (isFE
            ? const Color(0xFF10B981)
            : (isCoord ? const Color(0xFF8B5CF6) : const Color(0xFF6366F1)));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDF2F7)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showUserDetailModal(context, p),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: roleColor.withValues(alpha: 0.15),
                  child: Text(
                    name.toString().isNotEmpty ? name.toString()[0].toUpperCase() : '?',
                    style: TextStyle(
                      color: roleColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: _Palette.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: roleColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              roleStr,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: roleColor,
                              ),
                            ),
                          ),
                          if (p['mobile_number'] != null && p['mobile_number'].toString().isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              p['mobile_number'].toString(),
                              style: const TextStyle(fontSize: 11, color: _Palette.muted),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (p['is_active'] == false || p['is_active'] == 0 || p['is_active'] == '0')
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: const Text(
                      'Inactive',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFDC2626),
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

  Widget _monthlyOverview(double w) {
    return _glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _panelHeader(
                Icons.insights_rounded,
                _Palette.violet,
                _Palette.violetSoft,
                'Monthly Overview',
                null,
                'Weekly trend of care requests, field dispatches & community funds',
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.calendar_today_rounded, size: 12, color: _Palette.navy),
                    SizedBox(width: 6),
                    Text(
                      'This Month',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _Palette.navy),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              _metricPill(
                color: _Palette.red,
                label: 'Care Requests',
                value: '$activeRequests',
                change: '↑ 15%',
              ),
              _metricPill(
                color: _Palette.blue,
                label: 'Volunteers Dispatched',
                value: '$volsOnDuty',
                change: '↑ 8%',
              ),
              _metricPill(
                color: _Palette.amber,
                label: 'Total Collections',
                value: '₹${collections.toInt()}',
                change: 'Live',
              ),
            ],
          ),
          const SizedBox(height: 20),
          Column(
            children: [
              SizedBox(
                height: 160,
                width: double.infinity,
                child: CustomPaint(
                  painter: _MiniChartPainter(),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('Week 1', style: TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w500)),
                    Text('Week 2', style: TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w500)),
                    Text('Week 3', style: TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w500)),
                    Text('Week 4', style: TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w500)),
                    Text('Week 5', style: TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w500)),
                    Text('Today', style: TextStyle(fontSize: 11, color: _Palette.navy, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricPill({
    required Color color,
    required String label,
    required String value,
    required String change,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _Palette.navy,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      change,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _roleLabel(String role) {
  switch (role) {
    case 'secretary':
      return 'Coordinator';
    case 'volunteer':
      return 'Volunteer';
    case 'beneficiary':
      return 'Beneficiary';
    case 'nominee':
      return 'Nominee';
    case 'admin':
      return 'Admin';
    default:
      return role;
  }
}

String _profileRoleLabel(Map<String, dynamic> p) {
  final role = (p['role'] ?? '').toString();
  final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();
  final name = (p['full_name'] ?? '').toString().toLowerCase();

  if (role == 'volunteer') {
    if (vType == 'salaried' || name.contains('(field exec)')) {
      return 'Field Executive';
    }
    return 'Volunteer';
  }
  return _roleLabel(role);
}

void _showEditUserDialog(
  BuildContext context,
  Map<String, dynamic> user, {
  VoidCallback? onSaved,
}) async {
  final role = (user['role'] ?? 'beneficiary').toString();
  final normRole = role.toLowerCase().trim();
  final isStaff = normRole == 'volunteer' || normRole == 'field_executive' || normRole == 'field_exec' || normRole == 'field_executive_volunteer' || normRole == 'both';
  final userId = (user['id'] ?? '').toString();
  final nameCtrl = TextEditingController(text: user['full_name']?.toString() ?? '');
  final phoneCtrl = TextEditingController(text: user['phone']?.toString() ?? '');
  final emailCtrl = TextEditingController(text: user['email']?.toString() ?? '');
  final addressCtrl = TextEditingController(text: user['address']?.toString() ?? '');
  final pwdCtrl = TextEditingController();
  
  final initialNomineeName = (user['nominee_name'] ??
          user['nomineeName'] ??
          user['emergency_name'] ??
          user['nominee'] ??
          user['emergency_contact_name'] ??
          '')
      .toString();
  final initialNomineePhone = (user['nominee_phone'] ??
          user['nomineePhone'] ??
          user['emergency_phone'] ??
          user['nominee_mobile'] ??
          user['emergency_contact_phone'] ??
          '')
      .toString();
  final initialNomineeRel = (user['nominee_relation'] ??
          user['nominee_relationship'] ??
          user['emergency_relationship'] ??
          user['relationship'] ??
          user['nomineeRel'] ??
          'Son')
      .toString();

  final ageCtrl = TextEditingController();
  final nomineeNameCtrl = TextEditingController(text: initialNomineeName);
  final nomineePhoneCtrl = TextEditingController(text: initialNomineePhone);
  final nomineeRelCtrl = TextEditingController(text: initialNomineeRel.isNotEmpty ? initialNomineeRel : 'Son');
  final prefAreaCtrl = TextEditingController();
  
  String selSex = 'Male';
  String? selBloodGroup;
  final Set<String> selHospitalIds = {};
  if (user['hospital_id'] != null) {
    final rawHosp = user['hospital_id'].toString().trim();
    if (rawHosp.isNotEmpty) {
      selHospitalIds.addAll(rawHosp.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
    }
  }
  final isUserDual = role == 'field_executive_volunteer' || role == 'both' || user['volunteer_type'] == 'both';
  String selVolunteerType = isUserDual
      ? 'both'
      : ((user['volunteer_type'] == 'salaried' || role == 'field_executive' || role == 'field_exec') ? 'salaried' : 'part_time');
  final rawActive = user['is_active'];
  bool isActive = rawActive == true || rawActive == 1 || rawActive == '1' || rawActive == 'true' || rawActive == null;
  bool hidePwd = true;
  bool isSubmitting = false;
  String? photoUrl = user['photo_url']?.toString();

  if (role == 'beneficiary' && userId.isNotEmpty) {
    try {
      final bRow = await supa.from('beneficiaries').select('age, sex, blood_group').eq('id', userId).maybeSingle();
      if (bRow != null) {
        if (bRow['age'] != null && bRow['age'].toString().isNotEmpty) ageCtrl.text = bRow['age'].toString();
        if (bRow['sex'] != null && bRow['sex'].toString().isNotEmpty) selSex = bRow['sex'].toString();
        if (bRow['blood_group'] != null && bRow['blood_group'].toString().isNotEmpty) selBloodGroup = bRow['blood_group'].toString();
      }
      final phone = user['phone']?.toString().trim() ?? '';
      var emgRow = await supa.from('emergency_contacts').select('name, phone, relationship').eq('beneficiary_id', userId).maybeSingle();
      if (emgRow == null && phone.isNotEmpty && phone != userId) {
        emgRow = await supa.from('emergency_contacts').select('name, phone, relationship').eq('beneficiary_id', phone).maybeSingle();
      }
      if (emgRow != null) {
        if (emgRow['name'] != null && emgRow['name'].toString().trim().isNotEmpty) {
          nomineeNameCtrl.text = emgRow['name'].toString().trim();
        }
        if (emgRow['phone'] != null && emgRow['phone'].toString().trim().isNotEmpty) {
          nomineePhoneCtrl.text = emgRow['phone'].toString().trim();
        }
        if (emgRow['relationship'] != null && emgRow['relationship'].toString().trim().isNotEmpty) {
          nomineeRelCtrl.text = emgRow['relationship'].toString().trim();
        }
      }
    } catch (_) {}
  } else if ((role == 'volunteer' || role == 'field_executive' || role == 'field_exec' || role == 'field_executive_volunteer' || role == 'both' || isUserDual) && userId.isNotEmpty) {
    try {
      final vRow = await supa.from('volunteers').select('volunteer_type, hospital_id, preferred_area').eq('id', userId).maybeSingle();
      if (vRow != null) {
        if (vRow['volunteer_type'] != null) {
          final vt = vRow['volunteer_type'].toString();
          if (vt == 'both') {
            selVolunteerType = 'both';
          } else if (selVolunteerType != 'both') {
            selVolunteerType = vt;
          }
        }
        if (vRow['hospital_id'] != null) {
          final rawH = vRow['hospital_id'].toString().trim();
          if (rawH.isNotEmpty) {
            selHospitalIds.addAll(rawH.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
          }
        }
        if (vRow['preferred_area'] != null) prefAreaCtrl.text = vRow['preferred_area'].toString();
      }
    } catch (_) {}
  }

  if (!context.mounted) return;

  final bloodGroups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDState) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.edit_note_rounded, color: _Palette.violet, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Edit ${role == "secretary" ? "Coordinator" : (role == "field_executive" || role == "field_exec" || selVolunteerType == "salaried") ? "Field Executive" : role == "volunteer" ? "Volunteer" : "Beneficiary"} Profile',
                style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 16, color: _Palette.navy),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, color: _Palette.muted, size: 20),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProfileImagePicker(
                role: role,
                initialUrl: photoUrl,
                onImageSelected: (url) => photoUrl = url,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: const Icon(Icons.person_outline),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: InputDecoration(
                  labelText: 'Mobile Number *',
                  counterText: '',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Email Address',
                  prefixIcon: const Icon(Icons.email_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pwdCtrl,
                obscureText: hidePwd,
                decoration: InputDecoration(
                  labelText: 'New Password (Optional)',
                  hintText: 'Leave empty to keep unchanged',
                  helperText: 'Leave empty to keep unchanged. If changed, existing sessions will be invalidated.',
                  helperMaxLines: 2,
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(hidePwd ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setDState(() => hidePwd = !hidePwd),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: addressCtrl,
                decoration: InputDecoration(
                  labelText: 'Address',
                  prefixIcon: const Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              if (role == 'beneficiary') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Age',
                          prefixIcon: const Icon(Icons.cake_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        value: selSex,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Gender',
                          prefixIcon: const Icon(Icons.wc_outlined),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Male', child: Text('Male')),
                          DropdownMenuItem(value: 'Female', child: Text('Female')),
                          DropdownMenuItem(value: 'Other', child: Text('Other')),
                        ],
                        onChanged: (v) {
                          if (v != null) setDState(() => selSex = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selBloodGroup,
                  isExpanded: true,
                  hint: const Text('Select Blood Group'),
                  decoration: InputDecoration(
                    labelText: 'Blood Group',
                    prefixIcon: const Icon(Icons.bloodtype_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: bloodGroups
                      .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                      .toList(),
                  onChanged: (v) => setDState(() => selBloodGroup = v),
                ),
                const SizedBox(height: 14),
                const Divider(),
                const Row(
                  children: [
                    Icon(Icons.family_restroom_rounded, size: 18, color: _Palette.amber),
                    SizedBox(width: 6),
                    Text(
                      'Emergency Nominee / Family Contact',
                      style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13, color: _Palette.navy),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nomineeNameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Nominee Name',
                    hintText: 'e.g. Karthik A.',
                    prefixIcon: const Icon(Icons.person_pin_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nomineePhoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Nominee Mobile Number',
                    counterText: '',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nomineeRelCtrl,
                  decoration: InputDecoration(
                    labelText: 'Relationship (e.g. Son, Daughter, Spouse)',
                    prefixIcon: const Icon(Icons.group_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],

              if (role == 'volunteer' || role == 'field_executive' || role == 'field_exec' || role == 'field_executive_volunteer' || role == 'both' || isUserDual) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selVolunteerType,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Engagement Type',
                    prefixIcon: const Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'part_time', child: Text('Volunteer')),
                    DropdownMenuItem(value: 'salaried', child: Text('Field Executive')),
                    DropdownMenuItem(value: 'both', child: Text('Field Executive & Volunteer')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDState(() => selVolunteerType = v);
                  },
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<Hospital>>(
                  future: DataService.hospitals(),
                  builder: (context, snap) {
                    final hList = snap.data ?? [];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Assigned Hospital Hubs (Multi-Select):',
                              style: TextStyle(fontSize: 12, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.navy),
                            ),
                            if (hList.isNotEmpty)
                              InkWell(
                                onTap: () {
                                  setDState(() {
                                    if (selHospitalIds.length == hList.length) {
                                      selHospitalIds.clear();
                                    } else {
                                      selHospitalIds.addAll(hList.map((h) => h.id));
                                    }
                                    if (selHospitalIds.isNotEmpty) {
                                      prefAreaCtrl.text = selHospitalIds.map((id) => DataService.hospitalHubToCoverageArea(id)).toSet().join(', ');
                                    }
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                  child: Text(
                                    selHospitalIds.length == hList.length ? 'Deselect All' : 'Select All',
                                    style: const TextStyle(fontSize: 11, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.violet),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: hList.map((h) {
                            final isSel = selHospitalIds.contains(h.id);
                            return FilterChip(
                              label: Text(
                                h.name,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: isSel ? (!kIsWeb ? FontWeight.w500 : FontWeight.bold) : FontWeight.w500,
                                  color: isSel ? Colors.white : _Palette.navy,
                                ),
                              ),
                              selected: isSel,
                              selectedColor: _Palette.navy,
                              backgroundColor: _Palette.bg,
                              checkmarkColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: BorderSide(
                                  color: isSel ? _Palette.navy : _Palette.border,
                                  width: isSel ? 1.5 : 1,
                                ),
                              ),
                              onSelected: (selected) {
                                setDState(() {
                                  if (selected) {
                                    selHospitalIds.add(h.id);
                                  } else {
                                    selHospitalIds.remove(h.id);
                                  }
                                  if (selHospitalIds.isNotEmpty) {
                                    prefAreaCtrl.text = selHospitalIds.map((id) => DataService.hospitalHubToCoverageArea(id)).toSet().join(', ');
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: selHospitalIds.isNotEmpty ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: selHospitalIds.isNotEmpty ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A)),
                          ),
                          child: Row(
                            children: [
                              Icon(selHospitalIds.isNotEmpty ? Icons.check_circle_outline : Icons.info_outline, size: 14, color: selHospitalIds.isNotEmpty ? const Color(0xFF16A34A) : const Color(0xFFD97706)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  selHospitalIds.isNotEmpty
                                      ? 'Assigned to ${selHospitalIds.length} hospital${selHospitalIds.length > 1 ? "s" : ""}: ${selHospitalIds.map((id) => DataService.hospitalHubToCoverageArea(id)).toSet().join(", ")}'
                                      : '🌐 General Pool (Any Hospital / Dynamic)',
                                  style: TextStyle(fontSize: 11, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: selHospitalIds.isNotEmpty ? const Color(0xFF166534) : const Color(0xFF92400E)),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: prefAreaCtrl,
                  decoration: InputDecoration(
                    labelText: 'Preferred Coverage Area',
                    hintText: 'e.g. Peelamedu, RS Puram, Gandhipuram',
                    prefixIcon: const Icon(Icons.near_me_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],

              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _Palette.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _Palette.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(isActive ? Icons.check_circle_rounded : Icons.cancel_rounded,
                            color: isActive ? _Palette.green : _Palette.red, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          'Account Status (${isActive ? "Active" : "Disabled"})',
                          style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 13, color: _Palette.navy),
                        ),
                      ],
                    ),
                    Switch(
                      value: isActive,
                      activeColor: _Palette.green,
                      onChanged: (v) => setDState(() => isActive = v),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _Palette.muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _Palette.violet,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              minimumSize: const Size(130, 44),
            ),
            onPressed: isSubmitting
                ? null
                : () async {
                    if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().length < 10) {
                      AppPopup.showWarning(
                        ctx,
                        title: 'Invalid Input',
                        message: 'Please enter a valid Name and 10-digit Mobile Number.',
                      );
                      return;
                    }

                    final newPasswordInput = pwdCtrl.text.trim();
                    if (newPasswordInput.isNotEmpty && newPasswordInput.length < 6) {
                      AppPopup.showWarning(
                        ctx,
                        title: 'Weak Password',
                        message: 'New Password must be at least 6 characters long.',
                      );
                      return;
                    }

                    setDState(() => isSubmitting = true);

                    try {
                      final isDualUpdate = isStaff && selVolunteerType == 'both';
                      final effectiveRole = isStaff
                          ? (isDualUpdate
                              ? 'field_executive_volunteer'
                              : (selVolunteerType == 'salaried'
                                  ? 'field_executive'
                                  : (selVolunteerType == 'part_time' ? 'volunteer' : role)))
                          : role;
                      final effectiveVolunteerType = isStaff ? selVolunteerType : null;
                      final selHospitalIdStr = (isStaff && selHospitalIds.isNotEmpty) ? selHospitalIds.join(',') : null;
                      String? assignedHospNames;
                      if (isStaff && selHospitalIds.isNotEmpty) {
                        try {
                          final hList = await DataService.hospitals();
                          final names = hList.where((h) => selHospitalIds.contains(h.id)).map((h) => h.name).toList();
                          if (names.isNotEmpty) assignedHospNames = names.join(', ');
                        } catch (_) {}
                      }

                      await AuthService.updateProfileAdmin(
                        id: userId,
                        fullName: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        email: emailCtrl.text.trim().isEmpty ? null : emailCtrl.text.trim(),
                        role: effectiveRole,
                        volunteerType: effectiveVolunteerType,
                        photoUrl: photoUrl,
                        address: addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
                        isActive: isActive,
                        newPassword: newPasswordInput.isEmpty ? null : newPasswordInput,
                        age: int.tryParse(ageCtrl.text.trim()),
                        sex: selSex,
                        bloodGroup: selBloodGroup,
                        nomineeName: nomineeNameCtrl.text.trim().isEmpty ? null : nomineeNameCtrl.text.trim(),
                        nomineePhone: nomineePhoneCtrl.text.trim().isEmpty ? null : nomineePhoneCtrl.text.trim(),
                        nomineeRel: nomineeRelCtrl.text.trim().isEmpty ? null : nomineeRelCtrl.text.trim(),
                        hospitalId: selHospitalIdStr,
                        hospitalName: assignedHospNames,
                        preferredArea: isStaff ? (prefAreaCtrl.text.trim().isNotEmpty ? prefAreaCtrl.text.trim() : (assignedHospNames ?? 'Coimbatore (General Pool)')) : null,
                      );

                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        final pwdUpdated = newPasswordInput.isNotEmpty;
                        AppPopup.showSuccess(
                          context,
                          title: 'Staff Profile Updated',
                          message: pwdUpdated
                              ? '✓ Profile and Password updated! User sessions invalidated.'
                              : '✓ Profile updated successfully!',
                        );
                      }
                      onSaved?.call();
                    } catch (e) {
                      setDState(() => isSubmitting = false);
                      if (ctx.mounted) {
                        AppPopup.showError(
                          ctx,
                          title: 'Update Error',
                          message: 'Error updating staff: $e',
                        );
                      }
                    }
                  },
            child: isSubmitting
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: AppProgressIndicator(color: Colors.white, strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Saving...', style: TextStyle(color: Colors.white, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
                    ],
                  )
                : const Text('Save Changes', style: TextStyle(color: Colors.white, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
          ),
        ],
      ),
    ),
  );
}

Color _roleColor(String r) {
  switch (r) {
    case 'secretary':
      return _Palette.violet;
    case 'field_executive':
    case 'field_exec':
      return Colors.indigo;
    case 'nominee':
      return _Palette.amber;
    case 'volunteer':
      return _Palette.green;
    case 'beneficiary':
      return _Palette.blue;
    default:
      return _Palette.navy;
  }
}

void _showResetPasswordDialog(
  BuildContext context,
  Map<String, dynamic> user, {
  VoidCallback? onSaved,
}) {
  final name = (user['full_name'] ?? 'User').toString();
  final phone = (user['phone'] ?? '').toString();
  final userId = (user['id'] ?? '').toString();
  final role = (user['role'] ?? 'beneficiary').toString();
  final pwdCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool hidePwd = true;
  bool hideConfirm = true;
  bool isSubmitting = false;
  String? errorMsg;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _Palette.amber.withOpacity(0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.lock_reset_rounded, color: _Palette.amber, size: 22),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Reset Password',
                style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 17, color: _Palette.navy),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, color: _Palette.muted, size: 20),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _Palette.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _Palette.border),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: _roleColor(role).withOpacity(0.12),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _roleColor(role), fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13.5, color: _Palette.navy),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '$phone • ${_roleLabel(role)}',
                            style: const TextStyle(fontSize: 11.5, color: _Palette.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Enter the new password for this user. They will immediately use this password to sign in.',
                style: TextStyle(fontSize: 12.5, color: _Palette.text, height: 1.35),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pwdCtrl,
                obscureText: hidePwd,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'New Password *',
                  hintText: 'At least 6 characters',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                  suffixIcon: IconButton(
                    icon: Icon(hidePwd ? Icons.visibility_off : Icons.visibility, size: 20),
                    onPressed: () => setDState(() => hidePwd = !hidePwd),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmCtrl,
                obscureText: hideConfirm,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Confirm New Password *',
                  hintText: 'Re-enter same password',
                  prefixIcon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                  suffixIcon: IconButton(
                    icon: Icon(hideConfirm ? Icons.visibility_off : Icons.visibility, size: 20),
                    onPressed: () => setDState(() => hideConfirm = !hideConfirm),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  errorMsg!,
                  style: const TextStyle(color: _Palette.red, fontSize: 12, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600)),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _Palette.muted, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600))),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _Palette.amber,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              elevation: 0,
            ),
            icon: isSubmitting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: AppProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded, size: 17),
            label: Text(
              isSubmitting ? 'Updating...' : 'Set Password',
              style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13),
            ),
            onPressed: isSubmitting
                ? null
                : () async {
                    final newPass = pwdCtrl.text.trim();
                    final confirmPass = confirmCtrl.text.trim();

                    if (newPass.isEmpty) {
                      setDState(() => errorMsg = 'Please enter a new password.');
                      return;
                    }
                    if (newPass.length < 6) {
                      setDState(() => errorMsg = 'Password must be at least 6 characters.');
                      return;
                    }
                    if (newPass != confirmPass) {
                      setDState(() => errorMsg = 'Passwords do not match.');
                      return;
                    }

                    setDState(() {
                      isSubmitting = true;
                      errorMsg = null;
                    });

                    try {
                      await AuthService.resetPasswordAdmin(
                        userId: userId,
                        phone: phone,
                        newPassword: newPass,
                      );

                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Row(
                              children: [
                                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text('✅ Password for $name updated successfully!'),
                                ),
                              ],
                            ),
                            backgroundColor: _Palette.green,
                            behavior: SnackBarBehavior.floating,
                            duration: const Duration(milliseconds: 2500),
                          ),
                        );
                      }
                      onSaved?.call();
                    } catch (e) {
                      setDState(() {
                        isSubmitting = false;
                        errorMsg = 'Failed to reset: $e';
                      });
                    }
                  },
          ),
        ],
      ),
    ),
  );
}

void _showUserDetailModal(BuildContext context, Map<String, dynamic> user, {VoidCallback? onRefresh}) {
  final role = (user['role'] ?? '').toString();
  final name = user['full_name'] ?? 'User';
  final phone = user['phone'] ?? '';
  final userId = user['id'] as String?;
  final isActive = user['is_active'] != false;
  final photoUrl = (user['photo_url'] ?? user['avatar_url'])?.toString();

  Color roleColor(String r) {
    switch (r) {
      case 'secretary': return _Palette.violet;
      case 'nominee': return _Palette.amber;
      case 'volunteer': return _Palette.green;
      case 'beneficiary': return _Palette.blue;
      default: return _Palette.navy;
    }
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.65,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      expand: false,
      builder: (_, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: _Palette.border,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                InitialsAvatar(
                  name: name,
                  photoUrl: photoUrl,
                  radius: 28,
                  bg: roleColor(role).withValues(alpha: .14),
                  fg: roleColor(role),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                            color: _Palette.navy),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                                color: roleColor(role).withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(6)),
                            child: Text(_roleLabel(role).toUpperCase(),
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                                    color: roleColor(role))),
                          ),
                          if (!isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                  color: _Palette.redSoft,
                                  borderRadius: BorderRadius.circular(20)),
                              child: const Text('Inactive',
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                                      color: _Palette.red)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _Palette.amber,
                    side: const BorderSide(color: _Palette.amber, width: 1.2),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    minimumSize: const Size(50, 36),
                  ),
                  icon: const Icon(Icons.lock_reset_rounded, size: 15),
                  label: const Text('Reset Pwd', style: TextStyle(fontSize: 11.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
                  onPressed: () {
                    _showResetPasswordDialog(context, user, onSaved: onRefresh);
                  },
                ),
                const SizedBox(width: 6),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _Palette.violet,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    minimumSize: const Size(50, 36),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: const Text('Edit', style: TextStyle(fontSize: 12, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showEditUserDialog(context, user, onSaved: onRefresh);
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (phone.toString().isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _Palette.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.call_rounded, size: 18, color: Colors.white),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Call $name',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                              color: Colors.white),
                        ),
                      ),
                      Text(
                        ' ($phone)',
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                            color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 20),
            const Text('Account Information',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                    color: _Palette.navy)),
            const SizedBox(height: 12),
            _detailRow(Icons.phone_android_rounded, 'Mobile Number', phone.toString()),
            _detailRow(Icons.badge_rounded, 'Role / Access', _roleLabel(role)),
            _detailRow(Icons.person_outline_rounded, 'User ID', userId ?? '—'),
            _detailRow(
              Icons.calendar_today_rounded,
              (role == 'beneficiary' || role == 'nominee') ? 'Date of Registration' : 'Date of Joining',
              user['created_at'] != null
                  ? DateFormat('dd MMM yyyy').format(DateTime.tryParse(user['created_at'].toString()) ?? DateTime.now())
                  : '—',
            ),
            const SizedBox(height: 16),
            if (userId != null)
              FutureBuilder<Map<String, String>?>(
                future: _fetchExtraDetails(role, userId),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: Padding(
                            padding: EdgeInsets.all(12),
                            child: AppProgressIndicator()));
                  }
                  final data = snap.data;
                  if (data == null || data.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Profile & Care Details',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                              color: _Palette.navy)),
                      const SizedBox(height: 10),
                      for (final entry in data.entries)
                        _detailRow(
                            Icons.info_outline_rounded, entry.key, entry.value),
                      if (role == 'beneficiary' && data.containsKey('Emergency Nominee')) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _Palette.amberSoft,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _Palette.amber.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.family_restroom_rounded, color: _Palette.amber, size: 20),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Emergency Nominee / Family Contact',
                                      style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13.5, color: _Palette.navy),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _Palette.amber.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      data['Nominee Relationship'] ?? 'Nominee',
                                      style: const TextStyle(fontSize: 10.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.amber),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${data['Emergency Nominee']} · ${data['Nominee Mobile']}',
                                style: const TextStyle(fontSize: 13, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), color: _Palette.navy),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 10),
                              if ((data['Nominee Mobile'] ?? '').isNotEmpty && data['Nominee Mobile'] != '—')
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.call_rounded, color: Colors.white, size: 16),
                                    label: Text('Call Nominee (${data['Nominee Mobile']})', style: const TextStyle(fontSize: 12.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: Colors.white)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _Palette.amber,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      elevation: 0,
                                    ),
                                    onPressed: () => launchUrl(Uri.parse('tel:${data['Nominee Mobile']}')),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (role == 'nominee' && data.containsKey('Nominated for Beneficiary')) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _Palette.blueSoft,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _Palette.blue.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.elderly_rounded, color: _Palette.blue, size: 20),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Nominated for Beneficiary',
                                      style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13.5, color: _Palette.navy),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _Palette.blue.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      data['Relationship'] ?? 'Family Member',
                                      style: const TextStyle(fontSize: 10.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.blue),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                data['Nominated for Beneficiary'] ?? 'Beneficiary',
                                style: const TextStyle(fontSize: 13, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), color: _Palette.navy),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _Palette.violet,
                      side: const BorderSide(color: _Palette.violet, width: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 17),
                    label: const Text('Edit Profile', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13.5)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showEditUserDialog(context, user, onSaved: onRefresh);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _Palette.amber,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.lock_reset_rounded, size: 18),
                    label: const Text('Reset Password', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13.5)),
                    onPressed: () {
                      _showResetPasswordDialog(context, user, onSaved: onRefresh);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}

Widget _detailRow(IconData icon, String label, String val) {
  final isLong = val.length > 25;
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: _Palette.muted),
        ),
        const SizedBox(width: 10),
        Text('$label: ',
            style: const TextStyle(
                fontSize: 13.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), color: _Palette.muted)),
        Expanded(
          child: Text(
            val.isEmpty ? '—' : val,
            style: TextStyle(
                fontSize: isLong ? 11.5 : 13.5,
                fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                color: _Palette.text),
          ),
        ),
      ],
    ),
  );
}

Future<Map<String, String>?> _fetchExtraDetails(
    String role, String userId) async {
  try {
    if (role == 'beneficiary') {
      Map<String, dynamic>? res;
      try {
        res = await supa
            .from('beneficiaries')
            .select('beneficiary_code, blood_group, sex, age, existing_diseases')
            .eq('id', userId)
            .maybeSingle();
      } catch (_) {}

      if (res == null) {
        try {
          final p = await supa.from('profiles').select('beneficiary_code, blood_group, sex, age, existing_diseases').eq('id', userId).maybeSingle();
          if (p != null) res = p;
        } catch (_) {}
      }

      String? nomineeName;
      String? nomineePhone;
      String? nomineeRel;

      try {
        final emgRes = await supa
            .from('emergency_contacts')
            .select('name, phone, relationship')
            .eq('beneficiary_id', userId)
            .maybeSingle();
        if (emgRes != null) {
          nomineeName = emgRes['name']?.toString();
          nomineePhone = emgRes['phone']?.toString();
          nomineeRel = emgRes['relationship']?.toString();
        }
      } catch (_) {}

      final code = (res?['beneficiary_code'] != null && res!['beneficiary_code'].toString().isNotEmpty)
          ? res['beneficiary_code'].toString()
          : '—';
      final ageStr = (res?['age'] != null && res!['age'].toString().isNotEmpty)
          ? '${res['age']} yrs'
          : '';
      final sexStr = (res?['sex'] != null && res!['sex'].toString().isNotEmpty)
          ? res['sex'].toString()
          : '';
      final bloodStr = (res?['blood_group'] != null && res!['blood_group'].toString().isNotEmpty)
          ? res['blood_group'].toString()
          : '—';
      final diseases = (res?['existing_diseases'] is List && (res!['existing_diseases'] as List).isNotEmpty)
          ? (res['existing_diseases'] as List).join(', ')
          : 'None reported';

      String genderAge = '—';
      if (ageStr.isNotEmpty && sexStr.isNotEmpty) {
        genderAge = '$sexStr · $ageStr';
      } else if (ageStr.isNotEmpty) {
        genderAge = ageStr;
      } else if (sexStr.isNotEmpty) {
        genderAge = sexStr;
      }

      final Map<String, String> details = {
        'Beneficiary Code': code,
        'Gender / Age': genderAge,
        'Blood Group': bloodStr,
        'Medical Conditions': diseases,
      };

      if (nomineeName != null || nomineePhone != null) {
        details['Emergency Nominee'] = nomineeName ?? '—';
        details['Nominee Relationship'] = nomineeRel ?? 'Family Member';
        details['Nominee Mobile'] = nomineePhone ?? '—';
      }

      return details;
    } else if (role == 'volunteer' ||
        role == 'field_executive' ||
        role == 'field_exec' ||
        role == 'field_executive_volunteer' ||
        role.contains('exec') ||
        role.contains('volunteer')) {
      try {
        final res = await supa
            .from('volunteers')
            .select('volunteer_type, is_available, time_availability, preferred_area, hospital_id, hospital_name, govt_id_number, govt_id_type')
            .eq('id', userId)
            .maybeSingle();

        final vType = (res?['volunteer_type'] ?? '').toString().toLowerCase();
        final rawRole = role.toLowerCase();
        final isSalaried = vType == 'salaried' ||
            vType == 'full_time' ||
            rawRole == 'field_executive' ||
            rawRole == 'field_exec' ||
            userId.startsWith('field_exec') ||
            (userId == 'field_exec_1');

        // Resolve Assigned Hospital Name
        String hospDisplay = 'Unassigned / General Base';
        final rawHospName = (res?['hospital_name'] ?? '').toString().trim();
        final rawHospId = (res?['hospital_id'] ?? '').toString().trim();
        if (rawHospName.isNotEmpty && !rawHospName.toLowerCase().contains('unassigned')) {
          hospDisplay = rawHospName;
        } else if (rawHospId.isNotEmpty && !rawHospId.toLowerCase().contains('unassigned')) {
          try {
            final hospList = await DataService.hospitals();
            final ids = rawHospId.split(',').map((s) => s.trim().toLowerCase()).toSet();
            final matched = hospList
                .where((h) => ids.contains(h.id.toLowerCase()) || ids.contains(h.name.toLowerCase()))
                .map((h) => h.name)
                .toList();
            if (matched.isNotEmpty) {
              hospDisplay = matched.join(', ');
            } else {
              hospDisplay = rawHospId;
            }
          } catch (_) {
            hospDisplay = rawHospId;
          }
        }

        // Coverage Area
        final covArea = (res?['preferred_area'] != null && res!['preferred_area'].toString().isNotEmpty)
            ? res['preferred_area'].toString()
            : DataService.hospitalHubToCoverageArea(res?['hospital_id'], hospDisplay);

        // Govt ID Number Masking - NEVER use "Verified"
        final idNum = res?['govt_id_number']?.toString().trim();
        final idType = res?['govt_id_type']?.toString().trim();
        final last4 = (idNum != null && idNum.length > 4) ? idNum.substring(idNum.length - 4) : idNum;
        final idVal = (idNum != null && idNum.isNotEmpty) ? 'Recorded (**** $last4)' : 'Not Provided';
        final idKey = (idType != null && idType.isNotEmpty) ? idType : 'Aadhaar / Govt ID';

        final rawAvail = res?['time_availability']?.toString();
        final sched = VolunteerSchedule.parse(rawAvail, isSalaried: isSalaried);

        if (isSalaried && userId != 'volunteer_1') {
          return {
            'Executive Role': 'Field Executive',
            'Duty Status': (res?['is_available'] ?? true) ? '🟢 ON DUTY' : '🔴 OFF DUTY',
            'Assigned Hospital / Hub': hospDisplay,
            'Coverage Area': covArea,
            'Working Schedule': '📅 Mon – Sat (8 AM – 8 PM)',
            idKey: idVal,
          };
        }

        return {
          'Volunteer Type': 'Part-Time Volunteer',
          'Duty Status': (res?['is_available'] ?? true) ? '🟢 ON DUTY (Available)' : '🔴 OFF DUTY',
          'Assigned Hospital / Hub': hospDisplay,
          'Working Days Available': '📅 ${sched.displayDays}',
          'Shift Time Slots': '⏰ ${sched.displaySummary}',
          'Coverage Area': covArea,
          idKey: idVal,
        };
      } catch (_) {
        return {
          'Volunteer Type': (role.contains('exec')) ? 'Field Executive' : 'Part-Time Volunteer',
          'Duty Status': '🟢 ON DUTY (Available)',
          'Assigned Hospital / Hub': 'Coimbatore Emergency Care Center',
          'Working Days Available': '📅 Mon, Tue, Wed, Thu, Fri, Sat',
          'Shift Time Slots': '⏰ 9:00 AM – 11:00 AM, 2:00 PM – 4:00 PM',
          'Coverage Area': 'Peelamedu & Avinashi Road',
          'Aadhaar / Govt ID': 'Recorded (**** 4821)',
        };
      }
    } else if (role == 'secretary') {
      return {
        'Assigned Region': 'Coimbatore Headquarters',
        'System Access': 'Full Emergency Control Room',
      };
    } else if (role == 'nominee') {
      String? benName;
      String? benPhone;
      String? rel;

      try {
        final emgRes = await supa
            .from('emergency_contacts')
            .select('beneficiary_id, relationship, name, phone')
            .or('phone.eq.$userId,id.eq.$userId')
            .maybeSingle();
        if (emgRes != null) {
          rel = emgRes['relationship']?.toString();
          final bId = emgRes['beneficiary_id']?.toString();
          if (bId != null) {
            final pRes = await supa.from('profiles').select('full_name, phone').eq('id', bId).maybeSingle();
            benName = pRes?['full_name']?.toString();
            benPhone = pRes?['phone']?.toString();
          }
        }
      } catch (_) {}

      if (benName == null && (userId == 'nominee_1' || userId.contains('9000000008'))) {
        benName = 'Bharath';
        benPhone = '9344538722';
        rel = 'Nominee';
      }

      return {
        'Relationship': rel ?? 'Nominee / Family Contact',
        'Nominated for Beneficiary': benName != null ? '$benName ($benPhone)' : 'Bharath (9344538722)',
        'Access Permission': 'Emergency Alert Notifications & Hospital Updates',
      };
    }
  } catch (_) {}
  return null;
}

class _FilterChipItem {
  final String id;
  final String label;
  final IconData icon;
  const _FilterChipItem(this.id, this.label, this.icon);
}

// ─────────────────────────── USER DIRECTORY ───────────────────────────
class _UserDirectory extends StatefulWidget {
  final List<Map<String, dynamic>> profiles;
  final String initialFilter;
  final String? titleOverride;
  final String? subtitleOverride;
  final VoidCallback? onRefresh;
  const _UserDirectory({
    required this.profiles,
    this.initialFilter = 'all',
    this.titleOverride,
    this.subtitleOverride,
    this.onRefresh,
  });
  @override
  State<_UserDirectory> createState() => _UserDirectoryState();
}

class _UserDirectoryState extends State<_UserDirectory> {
  late String _filter;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void didUpdateWidget(covariant _UserDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter) {
      setState(() => _filter = widget.initialFilter);
    }
  }

  // Nominees are tied to a beneficiary — shown inside each beneficiary's
  // profile, not as a standalone account category.
  static const _filters = [
    _FilterChipItem('all', 'All Accounts', Icons.grid_view_rounded),
    _FilterChipItem('field_team', 'Field Team & Volunteers', Icons.directions_run_rounded),
    _FilterChipItem('field_exec', 'Field Executives', Icons.directions_walk_rounded),
    _FilterChipItem('volunteer', 'Volunteers', Icons.volunteer_activism_rounded),
    _FilterChipItem('beneficiary', 'Beneficiaries', Icons.elderly_rounded),
    _FilterChipItem('secretary', 'Coordinators', Icons.badge_rounded),
  ];

  Color _roleColor(String r) {
    switch (r) {
      case 'secretary':
        return _Palette.violet;
      case 'field_executive':
      case 'field_exec':
        return Colors.indigo;
      case 'nominee':
        return _Palette.amber;
      case 'volunteer':
        return _Palette.green;
      case 'beneficiary':
        return _Palette.blue;
      default:
        return _Palette.navy;
    }
  }

  IconData _roleIcon(String r) {
    switch (r) {
      case 'secretary':
        return Icons.badge_rounded;
      case 'field_executive':
      case 'field_exec':
        return Icons.directions_walk_rounded;
      case 'nominee':
        return Icons.family_restroom_rounded;
      case 'volunteer':
        return Icons.volunteer_activism_rounded;
      case 'beneficiary':
        return Icons.elderly_rounded;
      default:
        return Icons.shield_rounded;
    }
  }

  String _profileRoleLabel(Map<String, dynamic> p) {
    final r = (p['role'] ?? '').toString();
    final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();
    final name = (p['full_name'] ?? '').toString().toLowerCase();
    if (r == 'field_executive' || r == 'field_exec' || vType == 'salaried' || name.contains('(field exec)')) {
      return 'Field Exec';
    }
    if (r == 'volunteer') {
      return 'Volunteer';
    }
    if (r == 'secretary') {
      return 'Coordinator';
    }
    if (r == 'beneficiary') {
      return 'Beneficiary';
    }
    if (r == 'nominee') {
      return 'Nominee';
    }
    return r.isEmpty ? 'Member' : r;
  }

  @override
  Widget build(BuildContext context) {
    var list = widget.profiles.where((p) {
      final nameRaw = (p['full_name'] ?? '').toString().trim();
      final phoneRaw = (p['phone'] ?? '').toString().trim();
      if (nameRaw.isEmpty && phoneRaw.isEmpty) return false;

      final r = (p['role'] ?? '').toString();
      final name = nameRaw.toLowerCase();
      final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();

      // Nominees are never listed as standalone accounts — their details live
      // inside the linked beneficiary's profile.
      if (r == 'nominee') return false;

      final isFE = (r == 'field_executive' || r == 'field_exec' || (r == 'volunteer' && (vType == 'salaried' || name.contains('(field exec)'))));
      final isVol = (r == 'volunteer' && !isFE);

      if (_filter != 'all') {
        if (_filter == 'secretary' && r != 'secretary') return false;
        if (_filter == 'beneficiary' && r != 'beneficiary') return false;
        if (_filter == 'field_team') {
          if (!isFE && !isVol) return false;
        }
        if (_filter == 'field_exec' || _filter == 'field_executive') {
          if (!isFE) return false;
        }
        if (_filter == 'volunteer') {
          if (!isVol) return false;
        }
      }

      if (_q.isNotEmpty) {
        final cleanQ = _q.trim().toLowerCase();
        final name = (p['full_name'] ?? '').toString().toLowerCase();
        final phone = (p['phone'] ?? '').toString().toLowerCase();
        final email = (p['email'] ?? '').toString().toLowerCase();
        final nominee = (p['nominee_name'] ?? '').toString().toLowerCase();
        final nomineePhone = (p['nominee_phone'] ?? '').toString().toLowerCase();
        final address = (p['address'] ?? p['preferred_area'] ?? '').toString().toLowerCase();

        final matchesName = name.contains(cleanQ);
        final matchesPhone = phone.contains(cleanQ);
        final matchesEmail = email.contains(cleanQ);
        final matchesNominee = nominee.contains(cleanQ) || nomineePhone.contains(cleanQ);
        final matchesAddress = address.contains(cleanQ);

        // Only match explicit role keyword if filter is 'all' and query is at least 4 characters
        // (e.g. typing "volunteer" or "coordinator"), preventing 1-3 letter prefix/initial
        // searches (like 'v', 'e', 'x') from matching the internal role name ('field_executive').
        final roleLabel = _profileRoleLabel(p).toLowerCase();
        final matchesRole = _filter == 'all' && cleanQ.length >= 4 && roleLabel.contains(cleanQ);

        if (!matchesName && !matchesPhone && !matchesEmail && !matchesNominee && !matchesAddress && !matchesRole) {
          return false;
        }
      }
      return true;
    }).toList();

    String addButtonLabel;
    String defaultRole;
    switch (_filter) {
      case 'secretary':
        addButtonLabel = '+ Add Coordinator';
        defaultRole = 'secretary';
        break;
      case 'field_exec':
      case 'field_executive':
        addButtonLabel = '+ Add Field Exec';
        defaultRole = 'field_executive';
        break;
      case 'field_team':
        addButtonLabel = '+ Add Field Staff';
        defaultRole = 'field_executive';
        break;
      case 'volunteer':
        addButtonLabel = '+ Add Volunteer';
        defaultRole = 'volunteer';
        break;
      case 'beneficiary':
        addButtonLabel = '+ Add Beneficiary';
        defaultRole = 'beneficiary';
        break;
      case 'nominee':
        addButtonLabel = '+ Add Nominee';
        defaultRole = 'nominee';
        break;
      default:
        addButtonLabel = '+ Add Account';
        defaultRole = 'beneficiary';
        break;
    }

    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    final isMobile = width < 700;

    return ListView(
      padding: EdgeInsets.fromLTRB(isMobile ? 12 : 22, 12, isMobile ? 12 : 22, 35),
      children: [
        // ── 1. Top Header Hero Card ──
        Container(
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
              if (isMobile) ...[
                // Mobile Row 1: Icon + Title & Subtitle + Refresh Icon
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                      ),
                      child: Icon(_heroIcon, color: AppColors.gold, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _heroTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _heroSubtitle(list.length),
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Mobile Row 2: Add Button (Full Width, Clear Accent)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: AppColors.navy,
                      padding: const EdgeInsets.symmetric(vertical: 9.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 1,
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 16, color: AppColors.navy),
                    label: Text(
                      addButtonLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.navy,
                      ),
                    ),
                    onPressed: () => _showGlobalAddDialog(context, defaultRole: defaultRole, onSaved: widget.onRefresh),
                  ),
                ),
                const SizedBox(height: 12),
                // Mobile Row 3: Horizontal Scrollable Stat Pills
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _buildStatPillsForFilter(widget.profiles, list)
                        .map((p) => Padding(padding: const EdgeInsets.only(right: 8), child: p))
                        .toList(),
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
                            child: Icon(_heroIcon, color: AppColors.gold, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _heroTitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _heroSubtitle(list.length),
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
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: AppColors.navy,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 1,
                          ),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 17, color: AppColors.navy),
                          label: Text(
                            addButtonLabel,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                            ),
                          ),
                          onPressed: () => _showGlobalAddDialog(context, defaultRole: defaultRole, onSaved: widget.onRefresh),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _buildStatPillsForFilter(widget.profiles, list),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── 2. Prominent Search Box at Top ──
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
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: isMobile
                  ? 'Search by name, phone, area...'
                  : 'Search by name, phone, area, nominee, or ID...',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.navy, size: 20),
              suffixIcon: _q.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.cancel_rounded, color: Colors.grey, size: 18),
                      onPressed: () => setState(() => _q = ''),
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

        // ── 3. Segmented Role Filter Chips (when viewing field team or all accounts) ──
        if (_filter == 'field_team' || _filter == 'field_exec' || _filter == 'field_executive' || _filter == 'volunteer' || widget.titleOverride?.contains('Field') == true || widget.titleOverride?.contains('Volunteer') == true) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final allStaff = widget.profiles.where((p) {
                final r = (p['role'] ?? '').toString();
                final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();
                final n = (p['full_name'] ?? '').toString().toLowerCase();
                return r == 'field_executive' || r == 'field_exec' || r == 'volunteer' || vType == 'salaried' || n.contains('(field exec)');
              }).toList();
              final feList = allStaff.where((p) {
                final r = (p['role'] ?? '').toString();
                final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();
                final n = (p['full_name'] ?? '').toString().toLowerCase();
                return r == 'field_executive' || r == 'field_exec' || (r == 'volunteer' && (vType == 'salaried' || n.contains('(field exec)')));
              }).toList();
              final volList = allStaff.where((p) {
                final r = (p['role'] ?? '').toString();
                final vType = (p['volunteer_type'] ?? '').toString().toLowerCase();
                final n = (p['full_name'] ?? '').toString().toLowerCase();
                final isFE = r == 'field_executive' || r == 'field_exec' || (r == 'volunteer' && (vType == 'salaried' || n.contains('(field exec)')));
                return r == 'volunteer' && !isFE;
              }).toList();

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      showCheckmark: false,
                      selected: _filter == 'field_team',
                      avatar: Icon(Icons.people_alt_rounded, size: 16, color: _filter == 'field_team' ? Colors.white : _Palette.navy),
                      label: Text('All Field Team (${allStaff.length})'),
                      labelStyle: TextStyle(fontSize: 12.5, fontWeight: _filter == 'field_team' ? FontWeight.bold : FontWeight.w600, color: _filter == 'field_team' ? Colors.white : _Palette.navy),
                      backgroundColor: Colors.white,
                      selectedColor: _Palette.navy,
                      side: BorderSide(color: _filter == 'field_team' ? _Palette.navy : _Palette.border, width: 1.2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      onSelected: (sel) { if (sel) setState(() => _filter = 'field_team'); },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      showCheckmark: false,
                      selected: _filter == 'field_exec' || _filter == 'field_executive',
                      avatar: Icon(Icons.directions_run_rounded, size: 16, color: (_filter == 'field_exec' || _filter == 'field_executive') ? Colors.white : _Palette.navy),
                      label: Text('Field Executives (${feList.length})'),
                      labelStyle: TextStyle(fontSize: 12.5, fontWeight: (_filter == 'field_exec' || _filter == 'field_executive') ? FontWeight.bold : FontWeight.w600, color: (_filter == 'field_exec' || _filter == 'field_executive') ? Colors.white : _Palette.navy),
                      backgroundColor: Colors.white,
                      selectedColor: _Palette.navy,
                      side: BorderSide(color: (_filter == 'field_exec' || _filter == 'field_executive') ? _Palette.navy : _Palette.border, width: 1.2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      onSelected: (sel) { if (sel) setState(() => _filter = 'field_exec'); },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      showCheckmark: false,
                      selected: _filter == 'volunteer',
                      avatar: Icon(Icons.volunteer_activism_rounded, size: 16, color: _filter == 'volunteer' ? Colors.white : _Palette.navy),
                      label: Text('Volunteers (${volList.length})'),
                      labelStyle: TextStyle(fontSize: 12.5, fontWeight: _filter == 'volunteer' ? FontWeight.bold : FontWeight.w600, color: _filter == 'volunteer' ? Colors.white : _Palette.navy),
                      backgroundColor: Colors.white,
                      selectedColor: _Palette.navy,
                      side: BorderSide(color: _filter == 'volunteer' ? _Palette.navy : _Palette.border, width: 1.2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      onSelected: (sel) { if (sel) setState(() => _filter = 'volunteer'); },
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              );
            },
          ),
        ] else if (widget.titleOverride == null && _filter == 'all') ...[
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.map((f) {
                final isSel = _filter == f.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    showCheckmark: false,
                    selected: isSel,
                    avatar: Icon(
                      f.icon,
                      size: 16,
                      color: isSel ? Colors.white : _Palette.navy,
                    ),
                    label: Text(f.label),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                      color: isSel ? Colors.white : _Palette.navy,
                    ),
                    backgroundColor: Colors.white,
                    selectedColor: _Palette.navy,
                    side: BorderSide(
                      color: isSel ? _Palette.navy : _Palette.border,
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    onSelected: (sel) {
                      if (sel) setState(() => _filter = f.id);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],

        const SizedBox(height: 14),

        // ── 4. Records Grid / List ──
        if (list.isEmpty)
          Container(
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
                    _q.isNotEmpty
                        ? 'No accounts match "$_q"'
                        : 'No accounts found under this category',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                    textAlign: TextAlign.center,
                  ),
                  if (_q.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    TextButton.icon(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      label: const Text('Clear Search Filter'),
                      onPressed: () => setState(() => _q = ''),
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
              mainAxisExtent: 180,
            ),
            itemCount: list.length,
            itemBuilder: (ctx, i) => _userRow(list[i]),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) => _userRow(list[i]),
          ),
      ],
    );
  }

  String get _heroTitle {
    if (widget.titleOverride != null) return widget.titleOverride!;
    switch (_filter) {
      case 'secretary':
        return 'Coordinators Management';
      case 'field_exec':
      case 'field_executive':
        return 'Field Executives Directory';
      case 'volunteer':
        return 'Volunteers Directory';
      case 'beneficiary':
        return 'Beneficiaries Management';
      case 'field_team':
        return 'Field Team & Volunteers';
      default:
        return 'User & Staff Directory';
    }
  }

  String _heroSubtitle(int total) {
    if (widget.subtitleOverride != null) return widget.subtitleOverride!;
    switch (_filter) {
      case 'secretary':
        return 'All registered coordinators managing field teams & care operations ($total total)';
      case 'field_exec':
      case 'field_executive':
        return 'Salaried field officers & executive field responders ($total total)';
      case 'volunteer':
        return 'Active community volunteers & ground support staff ($total total)';
      case 'beneficiary':
        return 'All registered senior citizens & service beneficiaries ($total total)';
      case 'field_team':
        return 'Field executives and ground volunteers network ($total total)';
      default:
        return 'Comprehensive system user directory & access control ($total total)';
    }
  }

  IconData get _heroIcon {
    switch (_filter) {
      case 'secretary':
        return Icons.badge_rounded;
      case 'field_exec':
      case 'field_executive':
        return Icons.directions_walk_rounded;
      case 'volunteer':
        return Icons.volunteer_activism_rounded;
      case 'beneficiary':
        return Icons.elderly_rounded;
      case 'field_team':
        return Icons.directions_run_rounded;
      default:
        return Icons.manage_accounts_rounded;
    }
  }

  Widget _buildStatPill(String label, String count, IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label: $count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStatPillsForFilter(List<Map<String, dynamic>> allProfiles, List<Map<String, dynamic>> filteredList) {
    final total = filteredList.length;
    final activeCount = filteredList.where((p) => p['is_active'] != false).length;
    final inactiveCount = total - activeCount;

    if (_filter == 'all') {
      final coordinators = allProfiles.where((p) => (p['role'] ?? '') == 'secretary').length;
      final feCount = allProfiles.where((p) {
        final r = (p['role'] ?? '').toString();
        final v = (p['volunteer_type'] ?? '').toString().toLowerCase();
        final n = (p['full_name'] ?? '').toString().toLowerCase();
        return r == 'field_executive' || r == 'field_exec' || (r == 'volunteer' && (v == 'salaried' || n.contains('(field exec)')));
      }).length;
      final volCount = allProfiles.where((p) {
        final r = (p['role'] ?? '').toString();
        final v = (p['volunteer_type'] ?? '').toString().toLowerCase();
        final n = (p['full_name'] ?? '').toString().toLowerCase();
        final isFE = r == 'field_executive' || r == 'field_exec' || (r == 'volunteer' && (v == 'salaried' || n.contains('(field exec)')));
        return r == 'volunteer' && !isFE;
      }).length;
      final benCount = allProfiles.where((p) => (p['role'] ?? '') == 'beneficiary').length;

      return [
        _buildStatPill('Total Accounts', '$total', Icons.groups_rounded, const Color(0xFF60A5FA), const Color(0xFF3B82F6).withValues(alpha: 0.2)),
        _buildStatPill('Coordinators', '$coordinators', Icons.badge_rounded, const Color(0xFFA78BFA), const Color(0xFF8B5CF6).withValues(alpha: 0.2)),
        _buildStatPill('Field Execs', '$feCount', Icons.directions_walk_rounded, const Color(0xFF818CF8), const Color(0xFF6366F1).withValues(alpha: 0.2)),
        _buildStatPill('Volunteers', '$volCount', Icons.volunteer_activism_rounded, const Color(0xFF4ADE80), const Color(0xFF22C55E).withValues(alpha: 0.2)),
        _buildStatPill('Beneficiaries', '$benCount', Icons.elderly_rounded, const Color(0xFFFBBF24), const Color(0xFFF59E0B).withValues(alpha: 0.2)),
      ];
    } else if (_filter == 'beneficiary') {
      final withoutMobile = filteredList.where((p) {
        final ph = (p['phone'] ?? '').toString().trim();
        return ph.isEmpty || ph == 'null' || ph == 'None';
      }).length;
      final withMobile = total - withoutMobile;

      return [
        _buildStatPill('Total Beneficiaries', '$total', Icons.elderly_rounded, const Color(0xFFFBBF24), const Color(0xFFF59E0B).withValues(alpha: 0.2)),
        _buildStatPill('With Mobile', '$withMobile', Icons.phone_rounded, const Color(0xFF60A5FA), const Color(0xFF3B82F6).withValues(alpha: 0.2)),
        if (withoutMobile > 0)
          _buildStatPill('Pending Mobile', '$withoutMobile', Icons.mobile_off_rounded, const Color(0xFFF87171), const Color(0xFFEF4444).withValues(alpha: 0.2)),
      ];
    } else {
      return [
        _buildStatPill('Total', '$total', Icons.people_alt_rounded, const Color(0xFF60A5FA), const Color(0xFF3B82F6).withValues(alpha: 0.2)),
        if (inactiveCount > 0)
          _buildStatPill('Inactive', '$inactiveCount', Icons.pause_circle_rounded, const Color(0xFFF87171), const Color(0xFFEF4444).withValues(alpha: 0.2)),
      ];
    }
  }

  Widget _userRow(Map<String, dynamic> p) {
    final role = (p['role'] ?? '').toString();
    final color = _roleColor(role);
    final name = (p['full_name'] ?? 'User').toString().trim();
    final phone = (p['phone'] ?? '').toString().trim();
    final hasPhone = phone.isNotEmpty && phone != 'null' && phone != 'None';
    final isActive = p['is_active'] != false;
    final photoUrl = p['photo_url'] as String?;
    final address = (p['address'] ?? p['preferred_area'] ?? '').toString().trim();
    final hasNominee = role == 'beneficiary' &&
        p['nominee_name'] != null &&
        p['nominee_name'].toString().trim().isNotEmpty;
    final nomineeName = (p['nominee_name'] ?? '').toString().trim();
    final nomineePhone = (p['nominee_phone'] ?? '').toString().trim();
    final age = p['age']?.toString();
    final sex = p['sex']?.toString();
    final bloodGroup = p['blood_group']?.toString();
    final code = (p['beneficiary_code'] ?? '').toString().trim();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Avatar + Name + Role Pill + Status Pill
          Row(
            children: [
              InitialsAvatar(
                name: name,
                photoUrl: photoUrl,
                radius: 19,
                bg: color.withValues(alpha: 0.12),
                fg: color,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_roleIcon(role), size: 10, color: color),
                              const SizedBox(width: 3),
                              Text(
                                _profileRoleLabel(p).toUpperCase(),
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: color,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!isActive) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Inactive',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (code.isNotEmpty)
                      Text(
                        'ID: $code',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontFamily: 'monospace', fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Row 2: Phone number & Demographic Pills
          Row(
            children: [
              if (hasPhone) ...[
                const Icon(Icons.phone_rounded, size: 13, color: AppColors.green),
                const SizedBox(width: 4),
                Text(
                  phone,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.navy),
                ),
              ] else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mobile_off_rounded, size: 11, color: Color(0xFFB45309)),
                      SizedBox(width: 4),
                      Text(
                        'No Mobile',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                      ),
                    ],
                  ),
                ),
              if (age != null && age.isNotEmpty && age != 'null' && age != '—') ...[
                const SizedBox(width: 8),
                Text('• $age yrs', style: const TextStyle(fontSize: 12, color: Color(0xFF475569), fontWeight: FontWeight.w600)),
              ],
              if (bloodGroup != null && bloodGroup.isNotEmpty && bloodGroup != 'null' && bloodGroup != '—') ...[
                const SizedBox(width: 6),
                Text('• $bloodGroup', style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
              ],
            ],
          ),
          const SizedBox(height: 4),

          // Row 3: Nominee or Area/Address
          if (hasNominee)
            Text(
              'Nominee: $nomineeName${nomineePhone.isNotEmpty ? ' ($nomineePhone)' : ''}',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFFB45309), fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          else if (address.isNotEmpty && address != '—')
            Row(
              children: [
                const Icon(Icons.location_on_rounded, size: 12, color: Color(0xFF94A3B8)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    address,
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else
            const SizedBox(height: 12),

          const SizedBox(height: 8),

          // Row 4: Action Buttons (Primary Navy + Outlined Action)
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.person_rounded, size: 14),
                  label: const Text('View Profile', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 1,
                  ),
                  onPressed: () => _showUserDetailModal(context, p, onRefresh: widget.onRefresh),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_rounded, size: 13, color: AppColors.navy),
                label: const Text('Edit', style: TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.navy.withValues(alpha: 0.35), width: 1.1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _showEditUserDialog(context, p, onSaved: widget.onRefresh),
              ),
              if (hasPhone) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Call $phone',
                  icon: const Icon(Icons.call_rounded, color: AppColors.green, size: 17),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.green.withValues(alpha: 0.1),
                    padding: const EdgeInsets.all(8),
                    minimumSize: const Size(36, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

void _showGlobalAddDialog(BuildContext context, {String defaultRole = 'beneficiary', VoidCallback? onSaved}) {
  showCoordinatorAddMemberDialog(
    context,
    initialRole: defaultRole == 'all' ? 'field_executive' : defaultRole,
    onStaffCreated: onSaved,
  );
  return;
  final nameCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final pwdCtrl = TextEditingController(text: 'password123');
  final ageCtrl = TextEditingController();
  final addressCtrl = TextEditingController();
  final govtIdCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final emgContactCtrl = TextEditingController();
  final dobCtrl = TextEditingController();
  final dojCtrl = TextEditingController();
  final nomineeNameCtrl = TextEditingController();
  final nomineePhoneCtrl = TextEditingController();
  final nomineeRelCtrl = TextEditingController(text: 'Son');
  String selRole = defaultRole == 'all' ? 'beneficiary' : defaultRole;
  String selGovtIdType = 'Aadhaar';
  String? selBloodGroup;
  String? selHospitalId;
  String? selArea;
  String selSex = 'Male';
  bool hidePwd = true;
  bool ownTransport = true;
  bool needsFinancialSupport = false;
  String? photoUrl;

  final Set<String> selDays = {'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'};
  final Set<String> selShifts = {'9 AM – 11 AM', '2 PM – 4 PM'};
  bool isDayWiseSchedule = false;
  final Map<String, Set<String>> dayShiftsMap = {
    'Mon': {'9 AM – 11 AM', '2 PM – 4 PM'},
    'Tue': {'9 AM – 11 AM', '2 PM – 4 PM'},
    'Wed': {'9 AM – 11 AM', '2 PM – 4 PM'},
    'Thu': {'9 AM – 11 AM', '2 PM – 4 PM'},
    'Fri': {'9 AM – 11 AM', '2 PM – 4 PM'},
    'Sat': {'9 AM – 11 AM', '2 PM – 4 PM'},
    'Sun': {'9 AM – 11 AM'},
  };

  final bloodGroups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
  const coimbatoreAreas = [
    'RS Puram', 'Gandhipuram', 'Peelamedu', 'Saibaba Colony', 'Race Course',
    'Singanallur', 'Tidel Park', 'Ganapathy', 'Vadavalli', 'Kuniyamuthur',
    'Ukkadam', 'Ondipudur', 'Kovaipudur', 'Sulur', 'Pollachi Road',
    'Pappanaickenpalayam', 'Kalapatti', 'Sowripalayam', 'Ramanathapuram', 'Othakalmandapam',
  ];

  List<DropdownMenuItem<String>> getRoleItems() {
    return const [
      DropdownMenuItem(value: 'beneficiary', child: Text('Beneficiary')),
      DropdownMenuItem(value: 'secretary', child: Text('Coordinator')),
      DropdownMenuItem(value: 'field_executive', child: Text('Field Executive')),
      DropdownMenuItem(value: 'volunteer', child: Text('Volunteer')),
    ];
  }

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Expanded(
            child: Text(
              selRole == 'secretary'
                  ? 'Add New Coordinator'
                  : selRole == 'field_executive'
                      ? 'Add New Field Executive'
                      : selRole == 'volunteer'
                          ? 'Add New Volunteer'
                          : selRole == 'beneficiary'
                              ? 'Add New Beneficiary'
                              : selRole == 'nominee'
                                  ? 'Add New Nominee'
                                  : 'Add System Account',
              style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 16, color: _Palette.navy),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: _Palette.muted, size: 22),
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
      content: StatefulBuilder(
        builder: (ctx, setDState) => SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProfileImagePicker(
                role: selRole,
                onImageSelected: (url) => photoUrl = url,
              ),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                onChanged: (val) {
                  var digits = val.replaceAll(RegExp(r'\D'), '');
                  if (digits.length > 10) {
                    digits = digits.substring(0, 10);
                  }
                  if (digits != val) {
                    phoneCtrl.value = TextEditingValue(
                      text: digits,
                      selection: TextSelection.collapsed(offset: digits.length),
                    );
                  }
                  setDState(() {});
                },
                decoration: InputDecoration(
                  labelText: 'Username / Phone Number *',
                  counterText: '',
                  prefixIcon: const Icon(Icons.account_box_outlined),
                  helperText: phoneCtrl.text.isNotEmpty && phoneCtrl.text.length == 10
                      ? '✅ Valid 10-digit mobile number'
                      : null,
                  helperStyle: const TextStyle(color: Color(0xFF16A34A), fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 11.5),
                  errorText: (phoneCtrl.text.isNotEmpty && phoneCtrl.text.length < 10)
                      ? '⚠️ Mobile number must be 10 digits (${phoneCtrl.text.length}/10)'
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pwdCtrl,
                obscureText: hidePwd,
                decoration: InputDecoration(
                  labelText: 'Login Password *',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(hidePwd ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setDState(() => hidePwd = !hidePwd),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: selRole,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Account Role *',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                items: getRoleItems(),
                onChanged: (v) {
                  if (v != null) setDState(() => selRole = v);
                },
              ),
              if (selRole == 'beneficiary') ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: ageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Age',
                          prefixIcon: Icon(Icons.cake_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        value: selSex,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Gender',
                          prefixIcon: Icon(Icons.wc_outlined),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'Male', child: Text('Male')),
                          DropdownMenuItem(value: 'Female', child: Text('Female')),
                          DropdownMenuItem(value: 'Other', child: Text('Other')),
                        ],
                        onChanged: (v) {
                          if (v != null) setDState(() => selSex = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: selBloodGroup,
                  isExpanded: true,
                  hint: const Text('Select Blood Group (Optional)', overflow: TextOverflow.ellipsis),
                  decoration: const InputDecoration(
                    labelText: 'Blood Group',
                    prefixIcon: Icon(Icons.bloodtype_outlined),
                  ),
                  items: bloodGroups
                      .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                      .toList(),
                  onChanged: (v) => setDState(() => selBloodGroup = v),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Address (Optional)',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(),
                const Row(
                  children: [
                    Icon(Icons.family_restroom_rounded, size: 18, color: _Palette.amber),
                    SizedBox(width: 8),
                    Text(
                      'Emergency Nominee / Family Contact',
                      style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13, color: _Palette.navy),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nomineeNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nominee Full Name (Optional)',
                    hintText: 'e.g. Karthik A.',
                    prefixIcon: Icon(Icons.person_pin_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nomineePhoneCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  onChanged: (_) => setDState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Nominee Phone Number (10 digits)',
                    counterText: '',
                    hintText: 'e.g. 9000000008',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    helperText: nomineePhoneCtrl.text.isNotEmpty && nomineePhoneCtrl.text.length == 10
                        ? '✅ Valid 10-digit mobile number'
                        : null,
                    helperStyle: const TextStyle(color: Color(0xFF16A34A), fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 11.5),
                    errorText: (nomineePhoneCtrl.text.isNotEmpty && nomineePhoneCtrl.text.length < 10)
                        ? '⚠️ Nominee phone must be 10 digits (${nomineePhoneCtrl.text.length}/10)'
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nomineeRelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Relationship (e.g. Son, Daughter, Spouse)',
                    prefixIcon: Icon(Icons.group_outlined),
                  ),
                ),
              ],
              if (selRole == 'field_executive' || selRole == 'volunteer' || selRole == 'secretary') ...[
                const SizedBox(height: 14),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Address',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Address',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: dobCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Date of Birth (DD/MM/YYYY)',
                    prefixIcon: Icon(Icons.cake_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: dojCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Date of Joining (DD/MM/YYYY)',
                    prefixIcon: Icon(Icons.event_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: selGovtIdType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Government ID Proof Type',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Aadhaar', child: Text('Aadhaar Card')),
                    DropdownMenuItem(value: 'PAN Card', child: Text('PAN Card')),
                    DropdownMenuItem(value: 'Voter ID', child: Text('Voter ID Card')),
                    DropdownMenuItem(value: 'Driving License', child: Text('Driving License')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDState(() => selGovtIdType = v);
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  key: ValueKey('admin_govt_id_input_' + selGovtIdType),
                  controller: govtIdCtrl,
                  scrollPadding: const EdgeInsets.only(bottom: 160),
                  keyboardType: selGovtIdType == 'Aadhaar' ? TextInputType.number : TextInputType.text,
                  maxLength: selGovtIdType == 'Aadhaar' ? 12 : null,
                  decoration: InputDecoration(
                    labelText: '$selGovtIdType Number',
                    counterText: '',
                    prefixIcon: const Icon(Icons.credit_card_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: emgContactCtrl,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Emergency Contact Number',
                    counterText: '',
                    prefixIcon: Icon(Icons.contact_phone_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: selArea,
                  isExpanded: true,
                  hint: const Text('Select Preferred Area (Coimbatore)'),
                  decoration: const InputDecoration(
                    labelText: 'Preferred Area (within Coimbatore)',
                    prefixIcon: Icon(Icons.map_outlined),
                  ),
                  items: coimbatoreAreas
                      .map((a) => DropdownMenuItem(value: a, child: Text(a, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setDState(() => selArea = v),
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<Hospital>>(
                  future: HospitalService.fetchAllHospitals(activeOnly: true),
                  builder: (ctx, snap) {
                    final hList = snap.data ?? [];
                    return DropdownButtonFormField<String>(
                      value: selHospitalId,
                      isExpanded: true,
                      hint: const Text('Select Assigned Hospital'),
                      decoration: const InputDecoration(
                        labelText: 'Assigned Hospital / Hub',
                        prefixIcon: Icon(Icons.local_hospital_rounded, color: _Palette.green),
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Unassigned / General Base', overflow: TextOverflow.ellipsis)),
                        for (final h in hList)
                          DropdownMenuItem(
                            value: h.id,
                            child: Text(
                              h.area != null && h.area!.isNotEmpty
                                  ? '${h.name} (${h.area})'
                                  : h.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setDState(() => selHospitalId = v),
                    );
                  },
                ),
                if (selRole == 'volunteer') ...[
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Working Days Available *',
                          style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13, color: _Palette.navy)),
                      Text('${selDays.length} days selected',
                          style: const TextStyle(fontSize: 11, color: _Palette.muted, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600))),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final day in VolunteerSchedule.standardDays)
                        FilterChip(
                          selected: selDays.contains(day),
                          label: Text(day),
                          selectedColor: _Palette.violet,
                          checkmarkColor: Colors.white,
                          labelStyle: TextStyle(
                            color: selDays.contains(day) ? Colors.white : _Palette.navy,
                            fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                            fontSize: 12,
                          ),
                          onSelected: (sel) {
                            setDState(() {
                              if (sel) {
                                selDays.add(day);
                                dayShiftsMap.putIfAbsent(day, () => {'9 AM – 11 AM', '2 PM – 4 PM'});
                              } else {
                                selDays.remove(day);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text('Shift Schedule Mode:',
                          style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 13, color: _Palette.navy)),
                      const Spacer(),
                      ChoiceChip(
                        label: const Text('Uniform'),
                        selected: !isDayWiseSchedule,
                        selectedColor: _Palette.violet.withValues(alpha: 0.18),
                        labelStyle: TextStyle(
                          color: !isDayWiseSchedule ? _Palette.violet : _Palette.navy,
                          fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                          fontSize: 11,
                        ),
                        onSelected: (_) => setDState(() => isDayWiseSchedule = false),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Day-Wise Custom'),
                        selected: isDayWiseSchedule,
                        selectedColor: _Palette.violet.withValues(alpha: 0.18),
                        labelStyle: TextStyle(
                          color: isDayWiseSchedule ? _Palette.violet : _Palette.navy,
                          fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                          fontSize: 11,
                        ),
                        onSelected: (_) => setDState(() => isDayWiseSchedule = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!isDayWiseSchedule) ...[
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Available Time Slots (All Selected Days) *',
                          style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 12, color: _Palette.muted)),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final shift in VolunteerSchedule.standardShifts)
                          FilterChip(
                            selected: selShifts.contains(shift),
                            label: Text(shift),
                            selectedColor: _Palette.violet,
                            checkmarkColor: Colors.white,
                            labelStyle: TextStyle(
                              color: selShifts.contains(shift) ? Colors.white : _Palette.navy,
                              fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                              fontSize: 11.5,
                            ),
                            onSelected: (sel) {
                              setDState(() {
                                if (sel) selShifts.add(shift); else selShifts.remove(shift);
                              });
                            },
                          ),
                      ],
                    ),
                  ] else ...[
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Select Shifts for Each Active Day *',
                          style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 12, color: _Palette.muted)),
                    ),
                    const SizedBox(height: 6),
                    if (selDays.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text('Please select one or more days above first.',
                            style: TextStyle(fontSize: 11.5, color: _Palette.muted)),
                      )
                    else
                      for (final day in VolunteerSchedule.sortDays(selDays))
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: _Palette.navy.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _Palette.navy.withValues(alpha: 0.12)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.calendar_month_rounded, size: 13, color: _Palette.violet),
                                  const SizedBox(width: 6),
                                  Text('$day Slots',
                                      style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 12, color: _Palette.navy)),
                                  const Spacer(),
                                  Text(
                                    dayShiftsMap[day]?.isEmpty ?? true
                                        ? 'No shift selected'
                                        : '${dayShiftsMap[day]!.length} slots',
                                    style: const TextStyle(fontSize: 10.5, color: _Palette.muted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 5,
                                runSpacing: 5,
                                children: [
                                  for (final shift in VolunteerSchedule.standardShifts)
                                    FilterChip(
                                      label: Text(shift),
                                      selected: dayShiftsMap[day]?.contains(shift) ?? false,
                                      selectedColor: _Palette.violet,
                                      checkmarkColor: Colors.white,
                                      labelStyle: TextStyle(
                                        color: (dayShiftsMap[day]?.contains(shift) ?? false) ? Colors.white : _Palette.navy,
                                        fontSize: 10.5,
                                        fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                                      ),
                                      onSelected: (sel) {
                                        setDState(() {
                                          dayShiftsMap.putIfAbsent(day, () => {});
                                          if (sel) {
                                            dayShiftsMap[day]!.add(shift);
                                          } else {
                                            dayShiftsMap[day]!.remove(shift);
                                          }
                                        });
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                  ],
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Own Vehicle / Transport Available',
                        style: TextStyle(fontSize: 12.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600))),
                    value: ownTransport,
                    activeColor: _Palette.violet,
                    onChanged: (v) => setDState(() => ownTransport = v ?? true),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Needs Financial Support for Food/Commute',
                        style: TextStyle(fontSize: 12.5, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600))),
                    subtitle: const Text('Travel allowance or meal stipend required',
                        style: TextStyle(fontSize: 11, color: _Palette.muted)),
                    value: needsFinancialSupport,
                    activeColor: _Palette.violet,
                    onChanged: (v) => setDState(() => needsFinancialSupport = v ?? false),
                  ),
                ],
              ],
              const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel', style: TextStyle(color: _Palette.muted)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _Palette.violet,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().length < 10) return;

                        final pNum = phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
                        try {
                          final ex = await supa.from('profiles').select('id, full_name, role').eq('phone', pNum).maybeSingle();
                          if (ex != null) {
                            final exRole = (ex['role'] ?? '').toString().toLowerCase();
                            final exName = (ex['full_name'] ?? 'User').toString();
                            final isStaff = exRole == 'volunteer' || exRole == 'field_executive' || exRole == 'field_exec' || exRole == 'coordinator' || exRole == 'admin';
                            if (selRole == 'beneficiary' && isStaff) {
                              final staffTitle = exRole.contains('exec') ? 'Field Executive' : (exRole == 'volunteer' ? 'Volunteer' : 'Coordinator/Admin');
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  backgroundColor: Colors.red,
                                  content: Text('⚠️ Phone number belongs to $staffTitle "$exName". A Volunteer / Field Executive / Coordinator cannot be registered as a Beneficiary.'),
                                ));
                              }
                              return;
                            } else if (selRole != 'beneficiary' && exRole == 'beneficiary') {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  backgroundColor: Colors.red,
                                  content: Text('⚠️ Phone number is registered to Beneficiary "$exName". A Beneficiary cannot be registered as a Volunteer / Field Executive.'),
                                ));
                              }
                              return;
                            }
                          }
                        } catch (_) {}

                        try {
                          // Use registerAsAdmin so the ADMIN session is NOT overwritten
                          final newProf = await AuthService.registerAsAdmin(
                            phone: phoneCtrl.text.trim(),
                            password: pwdCtrl.text.trim(),
                            fullName: nameCtrl.text.trim(),
                            role: selRole,
                            volunteerType: selRole == 'field_executive'
                                ? 'salaried'
                                : (selRole == 'volunteer' ? 'part_time' : null),
                            photoUrl: photoUrl,
                            address: addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
                            email: emailCtrl.text.trim().isEmpty ? null : emailCtrl.text.trim(),
                          );

                          final newId = (newProf['id'] ?? '').toString();

                          // Save extra volunteer info if applicable
                          if (selRole == 'field_executive' || selRole == 'volunteer') {
                            String? assignedHospName;
                            if (selHospitalId != null) {
                              try {
                                final hList = await DataService.hospitals();
                                final match = hList.where((h) => h.id == selHospitalId);
                                if (match.isNotEmpty) assignedHospName = match.first.name;
                              } catch (_) {}
                            }
                            await StaffService.saveStaffLocally(
                              id: newId.isNotEmpty ? newId : 'local_${phoneCtrl.text.trim()}',
                              name: nameCtrl.text.trim(),
                              phone: phoneCtrl.text.trim(),
                              role: selRole,
                              volunteerType: selRole == 'field_executive' ? 'salaried' : 'part_time',
                              hospitalId: selHospitalId,
                              hospitalName: assignedHospName,
                            );
                            if (newId.isNotEmpty) {
                              try {
                                await supa.from('volunteers').upsert({
                                  'id': newId,
                                  'hospital_id': selHospitalId,
                                  'volunteer_type': selRole == 'field_executive' ? 'salaried' : 'part_time',
                                  'is_available': true,
                                  'govt_id_type': selGovtIdType,
                                  'govt_id_number': govtIdCtrl.text.trim(),
                                  'preferred_area': selArea ?? '',
                                  'area_filters': selArea == null ? [] : [selArea!],
                                  'emergency_contact_phone': emgContactCtrl.text.trim(),
                                  'own_transport': ownTransport,
                                  'time_availability': selRole == 'field_executive'
                                      ? 'Mon, Tue, Wed, Thu, Fri, Sat | 8 AM – 8 PM'
                                      : (isDayWiseSchedule
                                          ? VolunteerSchedule(
                                              isDayWise: true,
                                              days: selDays.toList(),
                                              dayShifts: dayShiftsMap.map((k, v) => MapEntry(k, v.toList())),
                                            ).toFormattedString()
                                          : VolunteerSchedule(
                                              isDayWise: false,
                                              days: selDays.toList(),
                                              shifts: selShifts.toList(),
                                            ).toFormattedString()),
                                });
                              } catch (_) {}
                            }
                          }

                          // Save extra beneficiary info & emergency nominee if applicable
                          if (newId.isNotEmpty && selRole == 'beneficiary') {
                            try {
                              await supa.from('beneficiaries').upsert({
                                'id': newId,
                                'membership_status': 'active',
                                if (ageCtrl.text.trim().isNotEmpty) 'age': int.tryParse(ageCtrl.text.trim()),
                                'sex': selSex,
                                if (selBloodGroup != null && selBloodGroup!.isNotEmpty) 'blood_group': selBloodGroup,
                              });

                              final nomPhone = nomineePhoneCtrl.text.trim();
                              final nomName = nomineeNameCtrl.text.trim();
                              final nomRel = nomineeRelCtrl.text.trim().isNotEmpty ? nomineeRelCtrl.text.trim() : 'Family Member';

                              if (nomPhone.length >= 10 || nomName.isNotEmpty) {
                                try {
                                  await supa.from('profiles').update({
                                    'nominee_name': nomName,
                                    'nominee_phone': nomPhone,
                                    'nominee_relation': nomRel,
                                  }).eq('id', newId);
                                } catch (_) {}
                              }

                              if (nomPhone.length >= 10) {
                                await supa.from('emergency_contacts').upsert({
                                  'beneficiary_id': newId,
                                  'name': nomName.isNotEmpty ? nomName : 'Nominee ($nomPhone)',
                                  'phone': nomPhone,
                                  'relationship': nomRel,
                                  'is_primary': true,
                                });

                                // Also create Nominee account
                                try {
                                  await AuthService.registerAsAdmin(
                                    phone: nomPhone,
                                    password: 'password123',
                                    fullName: nomName.isNotEmpty ? '$nomName (Nominee)' : 'Nominee ($nomPhone)',
                                    role: 'nominee',
                                  );
                                } catch (_) {}
                              }
                            } catch (_) {}
                          }

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Account created successfully ✓')),
                            );
                          }
                          // Refresh the admin profile list
                          onSaved?.call();
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Error: ${e.toString()}')),
                            );
                          }
                        }
                      },
                      child: const Text('Create Account', style: TextStyle(color: Colors.white, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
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

// ─────────────────────────── SOS / CASES LIST ───────────────────────────
class _CasesList extends StatefulWidget {
  final List<SosCase> cases;
  final String Function(String) nameOf;
  final String Function(String) phoneOf;
  const _CasesList({required this.cases, required this.nameOf, required this.phoneOf});

  @override
  State<_CasesList> createState() => _CasesListState();
}

class _CasesListState extends State<_CasesList> {
  String _q = '';
  String _statusFilter = 'all';
  String _dateFilter = 'all';
  DateTimeRange? _customRange;
  DateTime? _singleDate;
  DateTime? _fromDate;
  DateTime? _toDate;

  Future<void> _pickFrom() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDate: _fromDate ?? DateTime.now(),
      helpText: 'From date',
    );
    if (picked != null) setState(() => _fromDate = picked);
  }

  Future<void> _pickTo() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: _fromDate ?? DateTime(2024),
      lastDate: DateTime(2030),
      initialDate: _toDate ?? _fromDate ?? DateTime.now(),
      helpText: 'To date',
    );
    if (picked != null) setState(() => _toDate = picked);
  }

  Widget _countCard(
      String label, String value, Color color, IconData icon, String filterId) {
    final selected = _statusFilter == filterId;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _statusFilter = filterId),
      child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: selected ? color.withValues(alpha: .10) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: selected ? color : _Palette.border,
            width: selected ? 1.6 : 1),
      ),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                      color: color)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11.5, color: _Palette.muted)),
            ],
          ),
        ),
      ]),
    ),
    );
  }

  Widget _dateFieldButton(String label, DateTime? value, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _Palette.border),
        ),
        child: Row(children: [
          const Icon(Icons.calendar_today_rounded,
              size: 15, color: _Palette.violet),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 10, color: _Palette.muted)),
                Text(
                    value != null
                        ? DateFormat('dd MMM yyyy').format(value)
                        : 'Select date',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                        color: value != null ? _Palette.text : _Palette.muted)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  String get _dateFilterLabel {
    switch (_dateFilter) {
      case 'today':
        return 'Today';
      case 'yesterday':
        return 'Yesterday';
      case 'week':
        return 'Last 7 Days';
      case 'month':
        return 'This Month';
      case 'custom':
        if (_customRange != null) {
          return '${DateFormat('dd MMM').format(_customRange!.start)} - ${DateFormat('dd MMM').format(_customRange!.end)}';
        }
        return 'Custom Range';
      case 'single':
        if (_singleDate != null) {
          return DateFormat('dd MMM yyyy').format(_singleDate!);
        }
        return 'Pick a Date';
      default:
        return 'All Dates';
    }
  }

  Future<void> _pickSingleDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDate: _singleDate ?? DateTime.now(),
      helpText: 'Select a date',
    );
    if (picked != null) {
      setState(() {
        _singleDate = picked;
        _dateFilter = 'single';
      });
    }
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 7)),
            end: DateTime.now(),
          ),
    );
    if (picked != null) {
      setState(() {
        _customRange = picked;
        _dateFilter = 'custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CaseStreamBuilder(
      stream: SosService.liveQueueStream(),
      initialData: SosService.cachedLiveQueue,
      builder: (context, snap) {
        final rawList = snap.data ?? [];

        // 1. Contextual filter: Date & Search filters (defines current scoped subset)
        bool matchesDateAndSearch(SosCase c) {
          // Date Filter
          final now = DateTime.now();
          final tAt = c.triggeredAt;
          if (_dateFilter == 'today') {
            if (tAt.year != now.year ||
                tAt.month != now.month ||
                tAt.day != now.day) return false;
          } else if (_dateFilter == 'yesterday') {
            final yest = now.subtract(const Duration(days: 1));
            if (tAt.year != yest.year ||
                tAt.month != yest.month ||
                tAt.day != yest.day) return false;
          } else if (_dateFilter == 'week') {
            if (now.difference(tAt).inDays > 7) return false;
          } else if (_dateFilter == 'month') {
            if (tAt.year != now.year || tAt.month != now.month) return false;
          } else if (_dateFilter == 'custom' && _customRange != null) {
            final start = DateTime(_customRange!.start.year,
                _customRange!.start.month, _customRange!.start.day);
            final end = DateTime(_customRange!.end.year,
                _customRange!.end.month, _customRange!.end.day, 23, 59, 59);
            if (tAt.isBefore(start) || tAt.isAfter(end)) return false;
          } else if (_dateFilter == 'single' && _singleDate != null) {
            if (tAt.year != _singleDate!.year ||
                tAt.month != _singleDate!.month ||
                tAt.day != _singleDate!.day) return false;
          }

          // From / To range (independent visible pickers)
          if (_fromDate != null) {
            final start = DateTime(
                _fromDate!.year, _fromDate!.month, _fromDate!.day);
            if (tAt.isBefore(start)) return false;
          }
          if (_toDate != null) {
            final end = DateTime(
                _toDate!.year, _toDate!.month, _toDate!.day, 23, 59, 59);
            if (tAt.isAfter(end)) return false;
          }

          // Search Query (Hospital, Volunteer/Field Exec, Beneficiary, Request #)
          if (_q.isNotEmpty) {
            final q = _q.toLowerCase();
            final caseNum = c.displayCaseNumber.toLowerCase();
            final name = widget.nameOf(c.beneficiaryId).toLowerCase();
            final benName = c.beneficiaryName.toLowerCase();
            final phone = widget.phoneOf(c.beneficiaryId).toLowerCase();
            final benPhone = c.beneficiaryPhone.toLowerCase();
            final notes = (c.notes ?? '').toLowerCase();
            final hosp = (c.hospitalName ?? '').toLowerCase();
            final hospRaw = (c.raw['hospital_name'] ?? c.raw['hospital'] ?? '').toString().toLowerCase();
            final staffName = (c.assignedStaffName ?? '').toLowerCase();
            final staffPhone = (c.assignedStaffPhone ?? '').toLowerCase();
            final volName = (c.raw['volunteer_name'] ?? c.raw['assigned_exec_name'] ?? c.raw['assigned_staff_name'] ?? '').toString().toLowerCase();
            final sType = c.serviceType.toLowerCase();

            final matched = caseNum.contains(q) ||
                name.contains(q) ||
                benName.contains(q) ||
                phone.contains(q) ||
                benPhone.contains(q) ||
                notes.contains(q) ||
                hosp.contains(q) ||
                hospRaw.contains(q) ||
                staffName.contains(q) ||
                volName.contains(q) ||
                staffPhone.contains(q) ||
                sType.contains(q);

            if (!matched) return false;
          }

          return true;
        }

        // Contextual list matching current date / search filters
        final scopedList = rawList.where(matchesDateAndSearch).toList();

        // Category counts calculated dynamically based on selected filter
        final totalRequestsCount = scopedList.length;
        final activeCount = scopedList
            .where((c) => !['discharged', 'closed', 'resolved', 'cancelled']
                .contains(c.status.toLowerCase()))
            .length;
        final completedCount = scopedList
            .where((c) => ['discharged', 'closed', 'resolved']
                .contains(c.status.toLowerCase()))
            .length;
        final cancelledCount = scopedList
            .where((c) => c.status.toLowerCase() == 'cancelled')
            .length;

        // Final list displayed (filtered additionally by category/status pill)
        final list = scopedList.where((c) {
          final s = c.status.toLowerCase();
          if (_statusFilter == 'active') {
            if (['discharged', 'closed', 'resolved', 'cancelled'].contains(s)) {
              return false;
            }
          } else if (_statusFilter == 'completed') {
            if (!['discharged', 'closed', 'resolved'].contains(s)) return false;
          } else if (_statusFilter == 'cancelled') {
            if (s != 'cancelled') return false;
          }
          return true;
        }).toList();

        final hasContextFilter = _dateFilter != 'all' ||
            _fromDate != null ||
            _toDate != null ||
            _customRange != null ||
            _singleDate != null ||
            _q.isNotEmpty;

        final width = MediaQuery.of(context).size.width;
        final isDesktop = width >= 900;
        final isMobile = width < 700;

        return ListView(
          padding: EdgeInsets.fromLTRB(isMobile ? 12 : 22, 12, isMobile ? 12 : 22, 35),
          children: [
            // ── 1. Top Header Hero Card ──
            Container(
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
                      child: const Icon(Icons.emergency_rounded, color: AppColors.gold, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Emergency & Service Requests',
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
                            hasContextFilter
                                ? '$totalRequestsCount of ${rawList.length} requests matching filter'
                                : 'All care & dispatch requests across network ($totalRequestsCount total)',
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Mobile Row 2: Date Filter Dropdown
                PopupMenuButton<String>(
                  onSelected: (val) {
                    if (val == 'custom') {
                      _pickCustomRange();
                    } else if (val == 'single') {
                      _pickSingleDate();
                    } else {
                      setState(() {
                        _dateFilter = val;
                      });
                    }
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem(value: 'all', child: Text('📅 All Dates')),
                    PopupMenuItem(value: 'today', child: Text('📅 Today')),
                    PopupMenuItem(value: 'yesterday', child: Text('📅 Yesterday')),
                    PopupMenuItem(value: 'week', child: Text('📅 Last 7 Days')),
                    PopupMenuItem(value: 'month', child: Text('📅 This Month')),
                    PopupMenuItem(value: 'single', child: Text('📆 Pick a Specific Date...')),
                    PopupMenuItem(value: 'custom', child: Text('📆 Custom Date Range...')),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.gold),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _dateFilterLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down, color: Colors.white70),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Mobile Row 3: Horizontal Scrollable Stat Pills
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _buildCasesStatPill('Total Requests', '$totalRequestsCount', Icons.grid_view_rounded, const Color(0xFF60A5FA), 'all'),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _buildCasesStatPill('Active / Ongoing', '$activeCount', Icons.emergency_rounded, const Color(0xFFF87171), 'active'),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _buildCasesStatPill('Completed', '$completedCount', Icons.check_circle_rounded, const Color(0xFF4ADE80), 'completed'),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _buildCasesStatPill('Cancelled', '$cancelledCount', Icons.cancel_rounded, const Color(0xFF94A3B8), 'cancelled'),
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
                            child: const Icon(Icons.emergency_rounded, color: AppColors.gold, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Service Requests & Emergency Dispatch',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  hasContextFilter
                                      ? '$totalRequestsCount of ${rawList.length} requests matching filter ($_dateFilterLabel)'
                                      : 'All live and historical care & service requests across network ($totalRequestsCount total)',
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
                        PopupMenuButton<String>(
                          onSelected: (val) {
                            if (val == 'custom') {
                              _pickCustomRange();
                            } else if (val == 'single') {
                              _pickSingleDate();
                            } else {
                              setState(() {
                                _dateFilter = val;
                              });
                            }
                          },
                          itemBuilder: (ctx) => const [
                            PopupMenuItem(value: 'all', child: Text('📅 All Dates')),
                            PopupMenuItem(value: 'today', child: Text('📅 Today')),
                            PopupMenuItem(value: 'yesterday', child: Text('📅 Yesterday')),
                            PopupMenuItem(value: 'week', child: Text('📅 Last 7 Days')),
                            PopupMenuItem(value: 'month', child: Text('📅 This Month')),
                            PopupMenuItem(value: 'single', child: Text('📆 Pick a Specific Date...')),
                            PopupMenuItem(value: 'custom', child: Text('📆 Custom Date Range...')),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.gold),
                                const SizedBox(width: 6),
                                Text(
                                  _dateFilterLabel,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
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
                // Filter Stat Pills (Tap to filter status)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildCasesStatPill('Total Requests', '$totalRequestsCount', Icons.grid_view_rounded, const Color(0xFF60A5FA), 'all'),
                    _buildCasesStatPill('Active / Ongoing', '$activeCount', Icons.emergency_rounded, const Color(0xFFF87171), 'active'),
                    _buildCasesStatPill('Completed', '$completedCount', Icons.check_circle_rounded, const Color(0xFF4ADE80), 'completed'),
                    _buildCasesStatPill('Cancelled', '$cancelledCount', Icons.cancel_rounded, const Color(0xFF94A3B8), 'cancelled'),
                  ],
                ),
              ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── 2. Prominent Search Box at Top ──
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
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: isMobile
                      ? 'Search requests, beneficiary, hospital...'
                      : 'Search by Hospital, Volunteer/Field Exec, Beneficiary, Request #...',
                  hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.navy, size: 20),
                  suffixIcon: _q.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.cancel_rounded, color: Colors.grey, size: 18),
                          onPressed: () => setState(() => _q = ''),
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

            // ── 3. Requests Grid / List ──
            if (list.isEmpty)
              Container(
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
                      Builder(
                        builder: (context) {
                          final hasAnyFilter = _q.isNotEmpty ||
                              _statusFilter != 'all' ||
                              _dateFilter != 'all' ||
                              _fromDate != null ||
                              _toDate != null ||
                              _customRange != null ||
                              _singleDate != null;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                hasAnyFilter
                                    ? 'No requests match your selected filters.'
                                    : 'No service requests found in system.',
                                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                                textAlign: TextAlign.center,
                              ),
                              if (hasAnyFilter) ...[
                                const SizedBox(height: 10),
                                TextButton.icon(
                                  icon: const Icon(Icons.clear_rounded, size: 16),
                                  label: const Text('Reset All Filters'),
                                  onPressed: () => setState(() {
                                    _q = '';
                                    _statusFilter = 'all';
                                    _dateFilter = 'all';
                                    _fromDate = null;
                                    _toDate = null;
                                    _customRange = null;
                                    _singleDate = null;
                                  }),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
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
                  mainAxisExtent: 185,
                ),
                itemCount: list.length,
                itemBuilder: (ctx, i) => _buildCaseCard(list[i]),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (ctx, i) => _buildCaseCard(list[i]),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCasesStatPill(String label, String count, IconData icon, Color color, String filterId) {
    final isSelected = _statusFilter == filterId;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _statusFilter = filterId),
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

  Widget _buildCaseCard(SosCase c) {
    final s = c.status.toLowerCase();
    final isClosed = ['closed', 'discharged', 'resolved'].contains(s);
    final isCancelled = s == 'cancelled';
    final isTriggered = s == 'triggered';
    final statusColor = isClosed
        ? AppColors.green
        : (isCancelled
            ? const Color(0xFF94A3B8)
            : (isTriggered ? AppColors.red : const Color(0xFFF59E0B)));

    final benName = widget.nameOf(c.beneficiaryId).isNotEmpty && widget.nameOf(c.beneficiaryId) != 'Unknown'
        ? widget.nameOf(c.beneficiaryId)
        : (c.beneficiaryName.isNotEmpty ? c.beneficiaryName : 'Beneficiary');
    final benPhone = widget.phoneOf(c.beneficiaryId).isNotEmpty
        ? widget.phoneOf(c.beneficiaryId)
        : c.beneficiaryPhone;
    final hasPhone = benPhone.isNotEmpty && benPhone != 'null' && benPhone != 'None';
    final hosp = c.hospitalName ?? (c.raw['hospital_name'] ?? c.raw['hospital'] ?? '').toString();
    final staff = c.assignedStaffName ?? (c.raw['volunteer_name'] ?? c.raw['assigned_exec_name'] ?? '').toString();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Status Icon + Case Number + Status Badge + Service Tag
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isClosed
                      ? Icons.check_circle_rounded
                      : (isCancelled ? Icons.cancel_rounded : Icons.emergency_rounded),
                  color: statusColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            c.displayCaseNumber,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                              fontFamily: 'monospace',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            c.status.replaceAll('_', ' ').toUpperCase(),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        if (c.serviceType.isNotEmpty) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              c.serviceType.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF475569),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('dd MMM yyyy · hh:mm a').format(c.triggeredAt),
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Row 2: Beneficiary Details
          Row(
            children: [
              const Icon(Icons.person_rounded, size: 13, color: AppColors.navy),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  benName,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.navy),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (c.beneficiaryCode.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppColors.navy.withOpacity(0.2), width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.qr_code_2_rounded, size: 11, color: AppColors.navy),
                      const SizedBox(width: 3),
                      Text(
                        c.beneficiaryCode,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.navy, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
              ],
              if (hasPhone && !benPhone.toUpperCase().startsWith('BEN-')) ...[
                const SizedBox(width: 8),
                const Icon(Icons.phone_rounded, size: 12, color: AppColors.green),
                const SizedBox(width: 3),
                Text(
                  benPhone,
                  style: const TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.w600),
                ),
              ] else if (!hasPhone || benPhone.toUpperCase().startsWith('BEN-')) ...[
                const SizedBox(width: 6),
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
              ],
            ],
          ),
          const SizedBox(height: 4),

          // Row 3: Hospital or Assigned Staff Info
          if (hosp.isNotEmpty)
            Row(
              children: [
                const Icon(Icons.local_hospital_rounded, size: 12, color: Color(0xFF94A3B8)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Hospital: $hosp',
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else if (staff.isNotEmpty)
            Row(
              children: [
                const Icon(Icons.badge_rounded, size: 12, color: Color(0xFF94A3B8)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Assigned Staff: $staff',
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else
            const SizedBox(height: 12),

          const SizedBox(height: 8),

          // Row 4: Action Buttons (Navy Primary + Call Button)
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.visibility_rounded, size: 14),
                  label: const Text('View Case Details', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 1,
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => CaseDetailScreen(sosCase: c)),
                  ),
                ),
              ),
              if (hasPhone) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Call Beneficiary',
                  icon: const Icon(Icons.call_rounded, color: AppColors.green, size: 17),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.green.withValues(alpha: 0.1),
                    padding: const EdgeInsets.all(8),
                    minimumSize: const Size(36, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => launchUrl(Uri.parse('tel:$benPhone')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String id, String label, IconData icon, Color activeColor) {
    final active = _statusFilter == id;
    return ChoiceChip(
      showCheckmark: false,
      avatar: Icon(icon, size: 14, color: active ? Colors.white : activeColor),
      label: Text(label),
      selected: active,
      selectedColor: activeColor,
      backgroundColor: activeColor.withOpacity(0.08),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
        color: active ? Colors.white : activeColor,
      ),
      onSelected: (selected) {
        if (selected) setState(() => _statusFilter = id);
      },
    );
  }
}

// ─────────────────────────── PAYMENTS PAGE ───────────────────────────
class _PaymentsPage extends StatefulWidget {
  final double collections;
  const _PaymentsPage({required this.collections});
  @override
  State<_PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<_PaymentsPage> {
  final _searchCtrl = TextEditingController();
  String _groupBy = 'month'; // 'day' | 'month' | 'year'
  DateTime? _startDate;
  DateTime? _endDate;
  List<Map<String, dynamic>> _liveTxns = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchPayments();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchPayments() async {
    try {
      final raw = await PaymentService.getPayments();
      final list = <Map<String, dynamic>>[];
      for (final r in raw) {
        final profile = r['profiles'] as Map<String, dynamic>?;
        final name = profile?['full_name'] as String? ?? (r['donor_name'] ?? 'Anonymous Donor').toString();
        final amt = (double.tryParse(r['amount'].toString()) ?? 500.0).toInt();
        final purpose = (r['purpose'] ?? r['note'] ?? 'Elder Care Support Fund').toString();
        final mode = (r['method'] ?? 'Razorpay UPI / Online Gateway').toString();
        final rawDt = r['created_at']?.toString();
        final dt = rawDt != null ? (DateTime.tryParse(rawDt) ?? DateTime.now()) : DateTime.now();
        final timeStr = DateFormat('dd MMM yyyy, hh:mm a').format(dt);
        final refId = (r['payment_id'] ?? r['reference_id'] ?? r['id'] ?? 'TXN-${dt.millisecondsSinceEpoch}').toString();
        
        String fieldExec = (r['field_exec_name'] ?? r['collector_name'] ?? '').toString().trim();
        if (fieldExec.isEmpty) {
          fieldExec = 'Direct Online Donation (Abhayam App)';
        }

        list.add({
          'name': name,
          'amt': amt,
          'amtStr': '₹$amt',
          'mode': mode,
          'purpose': purpose,
          'time': timeStr,
          'date': dt,
          'refId': refId,
          'fieldExec': fieldExec,
          'status': 'COMPLETED',
        });
      }
      list.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));
      if (mounted) {
        setState(() {
          _liveTxns = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      helpText: 'Select Start Date (From)',
    );
    if (picked != null) {
      setState(() {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(_startDate!)) {
          _endDate = null;
        }
      });
    }
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final initial = _endDate ?? (_startDate ?? now);
    final validInitial = initial.isAfter(now) ? now : initial;
    final picked = await showDatePicker(
      context: context,
      initialDate: validInitial,
      firstDate: _startDate ?? DateTime(2024),
      lastDate: now,
      helpText: 'Select End Date (To)',
    );
    if (picked != null) {
      setState(() => _endDate = picked);
    }
  }

  void _showPaymentReceiptModal(BuildContext context, Map<String, dynamic> item) {
    final name = item['name']?.toString() ?? 'Anonymous Donor';
    final amt = item['amtStr']?.toString() ?? '₹${item['amt']}';
    final purpose = item['purpose']?.toString() ?? 'Elder Care Support Fund';
    final status = item['status']?.toString() ?? 'COMPLETED';
    final time = item['time']?.toString() ?? '';
    final refId = item['refId']?.toString() ?? 'TXN-${DateTime.now().year}-8849201';
    final fieldExec = item['fieldExec']?.toString() ?? 'Direct Online Donation (Abhayam App)';
    final mode = item['mode']?.toString() ?? 'Razorpay UPI / Online Gateway';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(22),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: _Palette.greenSoft,
                  child: const Icon(Icons.check_circle_rounded, color: _Palette.green, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Transaction Receipt', style: TextStyle(fontSize: 18, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.navy)),
                      Text('Payment Status: $status', style: const TextStyle(fontSize: 12.5, color: _Palette.green, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            _receiptDetailRow('Donor / Payer Name', name, Icons.person_rounded),
            _receiptDetailRow('Amount Collected', amt, Icons.payments_rounded, isBold: true),
            _receiptDetailRow('Payment Purpose', purpose, Icons.category_rounded),
            _receiptDetailRow('Date & Time', time, Icons.access_time_filled_rounded),
            _receiptDetailRow('Transaction Ref ID', refId, Icons.receipt_long_rounded),
            _receiptDetailRow('Attributed Source', fieldExec, Icons.volunteer_activism_rounded),
            _receiptDetailRow('Payment Mode', mode, Icons.account_balance_rounded),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                ),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
                label: const Text('Download Receipt (PDF)', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), fontSize: 14)),
                onPressed: () {
                  final String cleanAmt = amt.replaceAll(RegExp(r'[^\d.]'), '');
                  final String queryParams = 'payment_id=${Uri.encodeComponent(refId)}'
                      '&donor_name=${Uri.encodeComponent(name)}'
                      '&amount=${Uri.encodeComponent(cleanAmt)}'
                      '&purpose=${Uri.encodeComponent(purpose)}';
                  String downloadUrl = item['pdf_url']?.toString() ??
                      item['receipt_url']?.toString() ??
                      'https://app.abhayam.in/api_v2.php/donations/receipt?$queryParams';
                  if (name.isNotEmpty && !downloadUrl.contains('donor_name=')) {
                    downloadUrl += (downloadUrl.contains('?') ? '&' : '?') + 'donor_name=${Uri.encodeComponent(name)}';
                  }
                  if (cleanAmt.isNotEmpty && !downloadUrl.contains('amount=')) {
                    downloadUrl += '&amount=${Uri.encodeComponent(cleanAmt)}';
                  }
                  if (purpose.isNotEmpty && !downloadUrl.contains('purpose=')) {
                    downloadUrl += '&purpose=${Uri.encodeComponent(purpose)}';
                  }
                  launchUrl(Uri.parse(downloadUrl), mode: LaunchMode.externalApplication);
                },
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _Palette.navy,
                  side: const BorderSide(color: _Palette.navy, width: 1.2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close Receipt', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _receiptDetailRow(String label, String val, IconData icon, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _Palette.muted),
          const SizedBox(width: 10),
          Text('$label: ', style: const TextStyle(fontSize: 13, color: _Palette.muted, fontWeight: FontWeight.w500)),
          Expanded(
            child: Text(
              val,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: isBold ? 16 : 13.5,
                fontWeight: isBold ? (!kIsWeb ? FontWeight.w500 : FontWeight.bold) : (!kIsWeb ? FontWeight.w500 : FontWeight.w600),
                color: isBold ? _Palette.green : _Palette.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _inr(int n) =>
      '₹${NumberFormat.decimalPattern('en_IN').format(n)}';

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: AppProgressIndicator());
    }
    final txns = _liveTxns;

    final filtered = txns.where((t) {
      final d = t['date'] as DateTime;
      if (_startDate != null) {
        final s = DateTime(_startDate!.year, _startDate!.month, _startDate!.day, 0, 0, 0);
        if (d.isBefore(s)) return false;
      }
      if (_endDate != null) {
        final e = DateTime(_endDate!.year, _endDate!.month, _endDate!.day, 23, 59, 59);
        if (d.isAfter(e)) return false;
      }
      return true;
    }).toList();

    final total = filtered.fold<int>(0, (s, t) => s + (t['amt'] as int));
    final now = DateTime.now();
    final thisMonth = filtered.where((t) {
      final d = t['date'] as DateTime;
      return d.year == now.year && d.month == now.month;
    }).fold<int>(0, (s, t) => s + (t['amt'] as int));
    final count = filtered.length;
    final avg = count == 0 ? 0 : (total / count).round();
    final highest = filtered.fold<int>(
        0, (m, t) => (t['amt'] as int) > m ? t['amt'] as int : m);

    final Map<String, List<int>> monthly = {};
    final Map<String, DateTime> monthDate = {};
    for (final t in filtered) {
      final d = t['date'] as DateTime;
      final String key;
      final DateTime keyDate;
      if (_groupBy == 'day') {
        key = DateFormat('dd MMM yyyy').format(d);
        keyDate = DateTime(d.year, d.month, d.day);
      } else if (_groupBy == 'year') {
        key = DateFormat('yyyy').format(d);
        keyDate = DateTime(d.year);
      } else {
        key = DateFormat('MMMM yyyy').format(d);
        keyDate = DateTime(d.year, d.month);
      }
      monthly.putIfAbsent(key, () => [0, 0]);
      monthly[key]![0] += t['amt'] as int;
      monthly[key]![1] += 1;
      monthDate[key] = keyDate;
    }
    final months = monthly.keys.toList()
      ..sort((a, b) => monthDate[b]!.compareTo(monthDate[a]!));
    final maxMonth =
        monthly.values.fold<int>(0, (m, v) => v[0] > m ? v[0] : m);
    final breakdownTitle = _groupBy == 'day'
        ? 'Date-wise Breakdown'
        : _groupBy == 'year'
            ? 'Year-wise Breakdown'
            : 'Month-wise Breakdown';

    final q = _searchCtrl.text.trim().toLowerCase();
    final searchFiltered = filtered.where((t) {
      if (q.isEmpty) return true;
      final name = (t['name'] ?? '').toString().toLowerCase();
      final purpose = (t['purpose'] ?? '').toString().toLowerCase();
      final refId = (t['refId'] ?? '').toString().toLowerCase();
      final fieldExec = (t['fieldExec'] ?? '').toString().toLowerCase();
      final mode = (t['mode'] ?? '').toString().toLowerCase();
      final amt = (t['amt'] ?? '').toString().toLowerCase();
      return name.contains(q) || purpose.contains(q) || refId.contains(q) || fieldExec.contains(q) || mode.contains(q) || amt.contains(q);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
          children: [
            // 1. TOP NAVY GRADIENT HERO CARD
            _buildDonationsHeroHeaderCard(
              total: total,
              thisMonth: thisMonth,
              count: count,
              avg: avg,
              highest: highest,
              isDesktop: isDesktop,
            ),
            const SizedBox(height: 14),

            // 2. PROMINENT SEARCH BAR & DATE FILTERS
            _buildSearchAndDateFilterBar(),
            const SizedBox(height: 16),

            // 3. BREAKDOWN CARD (MONTHLY / DATE-WISE / YEARLY)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _Palette.border),
                boxShadow: const [
                  BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 3)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: _Palette.violet.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.bar_chart_rounded, color: _Palette.violet, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          breakdownTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                            color: _Palette.navy,
                          ),
                        ),
                      ),
                      // Filter: Date-wise / Monthly / Yearly
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: _Palette.bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _Palette.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _groupTab('Date-wise', 'day'),
                            _groupTab('Monthly', 'month'),
                            _groupTab('Yearly', 'year'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (final m in months.take(6))
                    _monthRow(m, monthly[m]![0], monthly[m]![1], maxMonth),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // 4. TRANSACTIONS FEED HEADER
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Text(
                      'Donation Transactions',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _Palette.navy),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Text(
                        '${searchFiltered.length} records',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _Palette.blue),
                      ),
                    ),
                  ],
                ),
                Text(
                  'Sorted by latest date',
                  style: const TextStyle(fontSize: 11.5, color: _Palette.muted),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 5. TRANSACTIONS GRID / LIST (2-Column on Desktop)
            if (searchFiltered.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _Palette.border),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 42, color: Colors.grey.shade300),
                      const SizedBox(height: 10),
                      const Text(
                        'No donations found',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: _Palette.navy),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Try adjusting your search keywords or date range filters.',
                        style: TextStyle(fontSize: 12, color: _Palette.muted),
                      ),
                    ],
                  ),
                ),
              )
            else if (isDesktop)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: searchFiltered.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 2.15,
                ),
                itemBuilder: (context, index) {
                  return _modernDonationCard(context, searchFiltered[index]);
                },
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: searchFiltered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  return _modernDonationCard(context, searchFiltered[index]);
                },
              ),
          ],
        );
      },
    );
  }

  // Top Navy Hero Header Card for Donations
  Widget _buildDonationsHeroHeaderCard({
    required int total,
    required int thisMonth,
    required int count,
    required int avg,
    required int highest,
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
            // Mobile Row 1: Icon + Title & Subtitle + Refresh Icon
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                  ),
                  child: const Icon(Icons.receipt_long_rounded, color: AppColors.gold, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text(
                        'Donations & Contributions',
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
                        'Charitable records, trust support & contributions',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_liveTxns.isNotEmpty) ...[
              const SizedBox(height: 12),
              // Mobile Row 2: Clear All Button
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade300,
                    side: BorderSide(color: Colors.red.shade300.withValues(alpha: 0.5)),
                    backgroundColor: Colors.red.withValues(alpha: 0.1),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                  icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                  label: const Text('Clear All Donations', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Clear Donations'),
                        content: const Text('Are you sure you want to delete all donation records? This cannot be undone.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: _Palette.red),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Delete All'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      setState(() => _loading = true);
                      try {
                        await supa.from('payments').delete();
                        await PaymentService.clearAllPayments();
                        await _fetchPayments();
                      } catch (_) {
                        if (mounted) setState(() => _loading = false);
                      }
                    }
                  },
                ),
              ),
            ],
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
                  child: const Icon(Icons.receipt_long_rounded, color: AppColors.gold, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Donations & Contributions',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Financial records of donations, charitable support & trust fund contributions',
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
                    if (_liveTxns.isNotEmpty)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade300,
                          side: BorderSide(color: Colors.red.shade300.withValues(alpha: 0.5)),
                          backgroundColor: Colors.red.withValues(alpha: 0.1),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                        icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                        label: const Text('Clear All', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Clear Donations'),
                              content: const Text('Are you sure you want to delete all donation records? This cannot be undone.'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                TextButton(
                                  style: TextButton.styleFrom(foregroundColor: _Palette.red),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Delete All'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            setState(() => _loading = true);
                            try {
                              await supa.from('payments').delete();
                              await PaymentService.clearAllPayments();
                              await _fetchPayments();
                            } catch (_) {
                              if (mounted) setState(() => _loading = false);
                            }
                          }
                        },
                      ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),

          // Clickable Hero Stat Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildDonationsStatPill(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Total Net Received',
                  count: _inr(total),
                  color: AppColors.gold,
                ),
                const SizedBox(width: 8),
                _buildDonationsStatPill(
                  icon: Icons.calendar_month_rounded,
                  label: 'This Month',
                  count: _inr(thisMonth),
                  color: const Color(0xFF8B5CF6),
                ),
                const SizedBox(width: 8),
                _buildDonationsStatPill(
                  icon: Icons.receipt_long_rounded,
                  label: 'Total Donations',
                  count: '$count',
                  color: const Color(0xFF38BDF8),
                ),
                const SizedBox(width: 8),
                _buildDonationsStatPill(
                  icon: Icons.trending_up_rounded,
                  label: 'Average',
                  count: _inr(avg),
                  color: const Color(0xFF10B981),
                ),
                const SizedBox(width: 8),
                _buildDonationsStatPill(
                  icon: Icons.emoji_events_rounded,
                  label: 'Highest',
                  count: _inr(highest),
                  color: const Color(0xFFF59E0B),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDonationsStatPill({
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

  // Prominent Search Bar & Date Filter Strip
  Widget _buildSearchAndDateFilterBar() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Palette.border),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search input
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search by donor name, purpose, reference ID, payment mode...',
              hintStyle: const TextStyle(fontSize: 13, color: _Palette.muted),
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
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),

          // Date Filter Pickers Row
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _pickStartDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: _startDate != null ? const Color(0xFFEFF6FF) : _Palette.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _startDate != null ? _Palette.blue : _Palette.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 14, color: _startDate != null ? _Palette.blue : _Palette.muted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _startDate != null ? 'From: ${DateFormat('dd MMM yyyy').format(_startDate!)}' : 'From Date',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _startDate != null ? FontWeight.bold : FontWeight.w500,
                              color: _startDate != null ? _Palette.navy : _Palette.muted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_startDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _startDate = null),
                            child: const Icon(Icons.close_rounded, size: 14, color: _Palette.muted),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _pickEndDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: _endDate != null ? const Color(0xFFEFF6FF) : _Palette.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _endDate != null ? _Palette.blue : _Palette.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.event_available_rounded, size: 14, color: _endDate != null ? _Palette.blue : _Palette.muted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _endDate != null ? 'To: ${DateFormat('dd MMM yyyy').format(_endDate!)}' : 'To Date',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _endDate != null ? FontWeight.bold : FontWeight.w500,
                              color: _endDate != null ? _Palette.navy : _Palette.muted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_endDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _endDate = null),
                            child: const Icon(Icons.close_rounded, size: 14, color: _Palette.muted),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_startDate != null || _endDate != null) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: _Palette.red,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 14),
                  label: const Text('Reset', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  onPressed: () => setState(() {
                    _startDate = null;
                    _endDate = null;
                  }),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // Modern Card Component for each donation
  Widget _modernDonationCard(BuildContext context, Map<String, dynamic> t) {
    final name = (t['name'] ?? 'Anonymous Donor').toString();
    final amt = (t['amtStr'] ?? _inr(t['amt'] as int)).toString();
    final purpose = (t['purpose'] ?? 'Elder Care Support Fund').toString();
    final time = (t['time'] ?? '').toString();
    final status = (t['status'] ?? 'COMPLETED').toString();
    final refId = (t['refId'] ?? '').toString();
    final fieldExec = (t['fieldExec'] ?? 'Direct Online Donation (Abhayam App)').toString();
    final mode = (t['mode'] ?? 'Razorpay UPI / Online Gateway').toString();

    final initials = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'D';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Palette.border),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Header Row: Avatar + Donor Name + Amount
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: AppColors.gold.withValues(alpha: 0.15),
                child: Text(
                  initials,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.navy),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: _Palette.navy),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      time,
                      style: const TextStyle(fontSize: 11, color: _Palette.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF86EFAC)),
                ),
                child: Text(
                  amt,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),
          const Divider(height: 1, color: _Palette.border),
          const SizedBox(height: 8),

          // Metadata Details Rows
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.volunteer_activism_rounded, size: 13, color: _Palette.muted),
                  const SizedBox(width: 4),
                  Text(
                    purpose,
                    style: const TextStyle(fontSize: 11.5, color: _Palette.navy, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.receipt_long_rounded, size: 13, color: _Palette.muted),
                  const SizedBox(width: 4),
                  Text(
                    refId,
                    style: const TextStyle(fontSize: 11, color: _Palette.muted),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.badge_rounded, size: 13, color: _Palette.muted),
                  const SizedBox(width: 4),
                  Text(
                    fieldExec,
                    style: const TextStyle(fontSize: 11, color: _Palette.muted),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_balance_wallet_rounded, size: 13, color: _Palette.muted),
                  const SizedBox(width: 4),
                  Text(
                    mode,
                    style: const TextStyle(fontSize: 11, color: _Palette.muted),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Action Buttons: PDF Receipt + View Details
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 14),
                  label: const Text('Download PDF', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                  onPressed: () {
                    final String cleanAmt = amt.replaceAll(RegExp(r'[^\d.]'), '');
                    final String queryParams = 'payment_id=${Uri.encodeComponent(refId)}'
                        '&donor_name=${Uri.encodeComponent(name)}'
                        '&amount=${Uri.encodeComponent(cleanAmt)}'
                        '&purpose=${Uri.encodeComponent(purpose)}';
                    String downloadUrl = t['pdf_url']?.toString() ??
                        t['receipt_url']?.toString() ??
                        'https://app.abhayam.in/api_v2.php/donations/receipt?$queryParams';
                    if (name.isNotEmpty && !downloadUrl.contains('donor_name=')) {
                      downloadUrl += (downloadUrl.contains('?') ? '&' : '?') + 'donor_name=${Uri.encodeComponent(name)}';
                    }
                    if (cleanAmt.isNotEmpty && !downloadUrl.contains('amount=')) {
                      downloadUrl += '&amount=${Uri.encodeComponent(cleanAmt)}';
                    }
                    if (purpose.isNotEmpty && !downloadUrl.contains('purpose=')) {
                      downloadUrl += '&purpose=${Uri.encodeComponent(purpose)}';
                    }
                    launchUrl(Uri.parse(downloadUrl), mode: LaunchMode.externalApplication);
                  },
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _Palette.navy,
                  side: const BorderSide(color: _Palette.border),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _showPaymentReceiptModal(context, t),
                child: const Text('Details', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statMini(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _Palette.border),
      ),
      child: Row(children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                        color: color)),
              ),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: _Palette.muted)),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _groupTab(String label, String id) {
    final sel = _groupBy == id;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _groupBy = id),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: sel
                ? const [
                    BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 6,
                        offset: Offset(0, 2))
                  ]
                : null,
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                  color: sel ? _Palette.violet : _Palette.muted)),
        ),
      ),
    );
  }

  Widget _monthRow(String month, int amount, int count, int maxAmount) {
    final frac = maxAmount == 0 ? 0.0 : amount / maxAmount;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(month,
              style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: (!kIsWeb ? (!kIsWeb ? FontWeight.w500 : FontWeight.w600) : FontWeight.w700),
                  color: _Palette.navy)),
          Text('${_inr(amount)}  ·  $count donation${count == 1 ? '' : 's'}',
              style: const TextStyle(fontSize: 12.5, color: _Palette.muted)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: frac,
            minHeight: 9,
            backgroundColor: _Palette.bg,
            valueColor: const AlwaysStoppedAnimation(_Palette.violet),
          ),
        ),
      ]),
    );
  }

  Widget _paymentRow(BuildContext context, Map<String, dynamic> t) {
    final name = t['name'] as String? ?? 'Anonymous Donor';
    final amt = t['amtStr'] as String? ?? _inr(t['amt'] as int);
    final purpose = t['purpose'] as String? ?? 'Elder Care Support Fund';
    final time = t['time'] as String? ?? '';
    final status = t['status'] as String? ?? 'SUCCESS';

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _showPaymentReceiptModal(context, t),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: _Palette.bg, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          CircleAvatar(
              radius: 18,
              backgroundColor: _Palette.amberSoft,
              child: const Icon(Icons.currency_rupee_rounded,
                  color: _Palette.amber, size: 18)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                          color: _Palette.navy)),
                  Text('$purpose · $time',
                      style: const TextStyle(
                          fontSize: 12, color: _Palette.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(amt,
                style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                    color: _Palette.green)),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: _Palette.greenSoft,
                  borderRadius: BorderRadius.circular(6)),
              child: Text(status,
                  style: const TextStyle(
                      fontSize: 9,
                      fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                      color: _Palette.green)),
            ),
          ]),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: _Palette.muted, size: 18),
        ]),
      ),
    );
  }
}

// ─────────────────────────── ANALYTICS PAGE ───────────────────────────
// Donut chart for category distributions
class _DonutPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  _DonutPainter(this.values, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;
    final center = (Offset.zero & size).center;
    final radius = size.shortestSide / 2;
    final stroke = radius * 0.34;
    var start = -math.pi / 2;
    for (int i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * 2 * math.pi;
      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius - stroke / 2),
          start,
          sweep - 0.045,
          false,
          paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SettingsPage extends StatelessWidget {
  final Profile profile;
  const _SettingsPage({required this.profile});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 30), children: [
      const Text('Admin Settings & System Config',
          style: TextStyle(
              fontSize: 22, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.navy)),
      const Text('System parameters, trust emergency helpline & access controls',
          style: TextStyle(fontSize: 13, color: _Palette.muted)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _Palette.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Admin Account',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                  color: _Palette.navy)),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(
                backgroundColor: _Palette.violetSoft,
                child: Icon(Icons.shield_rounded, color: _Palette.violet)),
            title: Text(profile.fullName,
                style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
            subtitle: Text(profile.phone ?? ''),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: _Palette.violetSoft,
                  borderRadius: BorderRadius.circular(20)),
              child: const Text('SUPER ADMIN',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold),
                      color: _Palette.violet)),
            ),
          ),
          const Divider(),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Emergency Push Notifications',
                style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14)),
            subtitle: const Text('Receive immediate desktop alerts on new service requests'),
            value: true,
            onChanged: (v) {},
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Auto-Assign Nearest Field Executive',
                style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 14)),
            subtitle: const Text('Automatically dispatch closest available volunteer'),
            value: true,
            onChanged: (v) {},
          ),
        ]),
      ),
    ]);
  }
}

// ─────────────────────────── HOSPITAL MANAGEMENT PAGE ───────────────────────────
class _HospitalManagementPage extends StatefulWidget {
  const _HospitalManagementPage();

  @override
  State<_HospitalManagementPage> createState() => _HospitalManagementPageState();
}

class _HospitalManagementPageState extends State<_HospitalManagementPage> {
  List<Hospital> _hospitals = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await HospitalService.fetchAllHospitals(activeOnly: false);
    if (!mounted) return;
    setState(() {
      _hospitals = list;
      _loading = false;
    });
  }

  void _showAddHospitalDialog() {
    final nameCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.local_hospital_rounded, color: _Palette.green, size: 24),
            SizedBox(width: 10),
            Text('Add Partner Hospital',
                style: TextStyle(fontSize: 18, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.navy)),
          ],
        ),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Hospital Name *',
                    hintText: 'e.g. Apollo Hospital / MIOT',
                    prefixIcon: const Icon(Icons.business_rounded, color: _Palette.muted),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter hospital name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: areaCtrl,
                  decoration: InputDecoration(
                    labelText: 'Area / Region *',
                    hintText: 'e.g. Guindy / Anna Nagar',
                    prefixIcon: const Icon(Icons.location_on_rounded, color: _Palette.muted),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter area' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Address',
                    hintText: 'Complete street address',
                    prefixIcon: const Icon(Icons.map_rounded, color: _Palette.muted),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _Palette.muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _Palette.green,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              minimumSize: const Size(0, 44),
            ),
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                await HospitalService.addHospital(
                  name: nameCtrl.text.trim(),
                  area: areaCtrl.text.trim(),
                  phone: '',
                  address: addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ Hospital added successfully! Available across app dropdowns.'),
                    backgroundColor: _Palette.green,
                  ),
                );
                _load();
              }
            },
            child: const Text('Add Hospital', style: TextStyle(color: Colors.white, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    final isMobile = width < 700;

    final filtered = _hospitals.where((h) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return h.name.toLowerCase().contains(q) ||
          (h.area ?? '').toLowerCase().contains(q) ||
          (h.phone ?? '').toLowerCase().contains(q);
    }).toList();

    final totalCount = _hospitals.length;
    final activeCount = _hospitals.where((h) => h.isActive).length;
    final inactiveCount = totalCount - activeCount;

    return ListView(
      padding: EdgeInsets.fromLTRB(isMobile ? 12 : 22, 12, isMobile ? 12 : 22, 35),
      children: [
        // ── 1. Top Header Hero Card ──
        Container(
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
              if (isMobile) ...[
                // Mobile Row 1: Icon + Title & Subtitle + Refresh Icon
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
                      ),
                      child: const Icon(Icons.local_hospital_rounded, color: AppColors.gold, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Partner Hospital Network',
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
                            'Partner hospitals for emergency dispatch & network ($totalCount total)',
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Mobile Row 2: Add Button (Full Width)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: AppColors.navy,
                      padding: const EdgeInsets.symmetric(vertical: 9.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 1,
                    ),
                    icon: const Icon(Icons.add_location_alt_rounded, size: 16, color: AppColors.navy),
                    label: const Text(
                      'Add Partner Hospital',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.navy,
                      ),
                    ),
                    onPressed: _showAddHospitalDialog,
                  ),
                ),
                const SizedBox(height: 12),
                // Mobile Row 3: Horizontal Scrollable Stat Pills
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _buildStatPill('Total Hospitals', '$totalCount', Icons.local_hospital_rounded, const Color(0xFF60A5FA), const Color(0xFF3B82F6).withValues(alpha: 0.2)),
                      ),
                      if (inactiveCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _buildStatPill('Inactive', '$inactiveCount', Icons.pause_circle_rounded, const Color(0xFFF87171), const Color(0xFFEF4444).withValues(alpha: 0.2)),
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
                            child: const Icon(Icons.local_hospital_rounded, color: AppColors.gold, size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Partner Hospital Network',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Partner hospitals for emergency dispatch & network ($totalCount total)',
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
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.gold,
                            foregroundColor: AppColors.navy,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 1,
                          ),
                          icon: const Icon(Icons.add_location_alt_rounded, size: 17, color: AppColors.navy),
                          label: const Text(
                            'Add Hospital',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                            ),
                          ),
                          onPressed: _showAddHospitalDialog,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildStatPill('Total Hospitals', '$totalCount', Icons.local_hospital_rounded, const Color(0xFF60A5FA), const Color(0xFF3B82F6).withValues(alpha: 0.2)),
                    if (inactiveCount > 0)
                      _buildStatPill('Inactive', '$inactiveCount', Icons.pause_circle_rounded, const Color(0xFFF87171), const Color(0xFFEF4444).withValues(alpha: 0.2)),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── 2. Prominent Search Box at Top ──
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
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: isMobile
                  ? 'Search by name, area, or phone...'
                  : 'Search hospital by name, area, phone, or address...',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.navy, size: 20),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.cancel_rounded, color: Colors.grey, size: 18),
                      onPressed: () => setState(() => _query = ''),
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

        // ── 3. Hospitals Grid / List ──
        if (_loading)
          const Center(child: Padding(padding: EdgeInsets.all(40), child: AppProgressIndicator()))
        else if (filtered.isEmpty)
          Container(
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
                    _query.isNotEmpty
                        ? 'No hospitals match "$_query"'
                        : 'No hospitals found in directory',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                    textAlign: TextAlign.center,
                  ),
                  if (_query.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    TextButton.icon(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      label: const Text('Clear Search Filter'),
                      onPressed: () => setState(() => _query = ''),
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
              mainAxisExtent: 195,
            ),
            itemCount: filtered.length,
            itemBuilder: (ctx, i) => _buildHospitalCard(filtered[i]),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) => _buildHospitalCard(filtered[i]),
          ),
      ],
    );
  }

  Widget _buildStatPill(String label, String count, IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label: $count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHospitalCard(Hospital h) {
    final hasPhone = h.phone != null && h.phone!.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Icon + Name + Active Badge + Switch
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (h.isActive ? AppColors.green : Colors.grey.shade400).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.local_hospital_rounded,
                  color: h.isActive ? AppColors.green : Colors.grey.shade600,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            h.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.navy,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!h.isActive) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'INACTIVE',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (h.area != null && h.area!.isNotEmpty)
                      Row(
                        children: [
                          const Icon(Icons.location_on_rounded, size: 11, color: Color(0xFF64748B)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              h.area!,
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.75,
                child: Switch(
                  activeColor: AppColors.green,
                  value: h.isActive,
                  onChanged: (val) async {
                    await HospitalService.toggleHospitalStatus(h.id, val);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(val ? '✓ ${h.name} activated' : '⚠️ ${h.name} set to Inactive'),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                      _load();
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Row 2: Phone number & details
          Row(
            children: [
              if (hasPhone) ...[
                const Icon(Icons.phone_rounded, size: 13, color: AppColors.green),
                const SizedBox(width: 4),
                Text(
                  h.phone!,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.navy),
                ),
              ] else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text('No Phone Listed', style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
                ),
            ],
          ),
          const SizedBox(height: 4),

          // Row 3: Address
          if (h.address != null && h.address!.isNotEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.map_outlined, size: 12, color: Color(0xFF94A3B8)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    h.address!,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else
            const SizedBox(height: 12),

          const SizedBox(height: 8),

          // Row 4: Action Buttons (Navy Primary + Red Outline)
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.edit_rounded, size: 14),
                  label: const Text('Edit Details', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 1,
                  ),
                  onPressed: () => _showEditHospitalDialog(h),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.delete_outline_rounded, size: 13, color: Colors.red),
                label: const Text('Delete', style: TextStyle(fontSize: 12, color: Colors.red, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.red.withValues(alpha: 0.35), width: 1.1),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _confirmDeleteHospital(h),
              ),
              if (hasPhone) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Call ${h.phone}',
                  icon: const Icon(Icons.call_rounded, color: AppColors.green, size: 17),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.green.withValues(alpha: 0.1),
                    padding: const EdgeInsets.all(8),
                    minimumSize: const Size(36, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => launchUrl(Uri.parse('tel:${h.phone}')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _showEditHospitalDialog(Hospital h) {
    final nameCtrl = TextEditingController(text: h.name);
    final areaCtrl = TextEditingController(text: h.area ?? '');
    final phoneCtrl = TextEditingController(text: h.phone ?? '');
    final addressCtrl = TextEditingController(text: h.address ?? '');
    bool isActive = h.isActive;
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.edit_location_alt_rounded, color: _Palette.blue, size: 24),
              SizedBox(width: 10),
              Text('Edit Partner Hospital',
                  style: TextStyle(fontSize: 18, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.navy)),
            ],
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Hospital Name *',
                      prefixIcon: const Icon(Icons.business_rounded, color: _Palette.muted),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter hospital name' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: areaCtrl,
                    decoration: InputDecoration(
                      labelText: 'Area / Region *',
                      prefixIcon: const Icon(Icons.location_on_rounded, color: _Palette.muted),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter area' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Helpline / Contact Phone',
                      prefixIcon: const Icon(Icons.phone_rounded, color: _Palette.muted),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: addressCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Address',
                      prefixIcon: const Icon(Icons.map_rounded, color: _Palette.muted),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _Palette.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _Palette.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(isActive ? Icons.check_circle_rounded : Icons.cancel_rounded,
                                color: isActive ? _Palette.green : Colors.grey, size: 18),
                            const SizedBox(width: 8),
                            Text(
                              'Status: ${isActive ? "Active Hub" : "Inactive"}',
                              style: const TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.w600), fontSize: 13, color: _Palette.navy),
                            ),
                          ],
                        ),
                        Switch(
                          value: isActive,
                          activeColor: _Palette.green,
                          onChanged: (v) => setDState(() => isActive = v),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: _Palette.muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _Palette.blue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                minimumSize: const Size(0, 44),
              ),
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  await HospitalService.updateHospital(
                    id: h.id,
                    name: nameCtrl.text.trim(),
                    area: areaCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    address: addressCtrl.text.trim().isEmpty ? null : addressCtrl.text.trim(),
                    isActive: isActive,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('✅ Hospital details updated successfully!'),
                      backgroundColor: _Palette.green,
                    ),
                  );
                  _load();
                }
              },
              child: const Text('Save Changes', style: TextStyle(color: Colors.white, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteHospital(Hospital h) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: _Palette.red, size: 24),
            SizedBox(width: 8),
            Text('Delete Hospital', style: TextStyle(fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold), color: _Palette.navy, fontSize: 18)),
          ],
        ),
        content: Text('Are you sure you want to delete "${h.name}"? It will be removed from hospital lists & dropdowns.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: _Palette.muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _Palette.red,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              minimumSize: const Size(0, 44),
            ),
            onPressed: () async {
              await HospitalService.deleteHospital(h.id);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('🗑️ ${h.name} deleted successfully.'),
                  backgroundColor: _Palette.red,
                ),
              );
              _load();
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: (!kIsWeb ? FontWeight.w500 : FontWeight.bold))),
          ),
        ],
      ),
    );
  }
}
