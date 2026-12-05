import '../field_beneficiary_screen.dart';
import '../../core/logout_progress.dart';
import '../../core/case_stream_builder.dart';
import '../../core/async_ui.dart';
import '../../core/dashboard_back_scope.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../../core/app_config.dart';
import '../../core/bg_location.dart';
import '../../core/image_picker_helper.dart';
import '../../core/models.dart';
import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../case_detail_screen.dart';
import '../login_screen.dart';
import '../notifications_screen.dart';
import '../create_request_dialog.dart';
import '../beneficiary/donation_screen.dart';

/// Beneficiary name & phone lookup for a case (cached per session).
final Map<String, Map<String, String>> _volBenDetailsCache = {};
final Map<String, String> _volNameCache = {};
final RegExp _uuidRe =
    RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

Future<Map<String, String>> _fetchVolBenDetails(String id, SosCase c) async {
  if (_volBenDetailsCache.containsKey(c.id)) return _volBenDetailsCache[c.id]!;

  String name = c.beneficiaryName;
  String phone = c.beneficiaryPhone;
  String benCode = c.beneficiaryCode;
  String photoUrl = c.beneficiaryPhotoUrl;

  if (name.isEmpty || name == 'Beneficiary' || name == 'Beneficiary Member' || phone.isEmpty) {
    try {
      final p = await supa
          .from('profiles')
          .select('full_name, phone, photo_url')
          .eq('id', id)
          .maybeSingle();
      if (p != null) {
        if (p['full_name'] != null && p['full_name'].toString().isNotEmpty && p['full_name'] != 'Beneficiary') {
          name = p['full_name'].toString();
        }
        if (p['phone'] != null && p['phone'].toString().isNotEmpty) {
          final pPhone = p['phone'].toString().trim();
          if (!pPhone.toUpperCase().startsWith('BEN-') && pPhone.replaceAll(RegExp(r'\D'), '').length >= 10) {
            phone = pPhone;
          }
        }
        if (p['photo_url'] != null && p['photo_url'].toString().isNotEmpty) {
          photoUrl = p['photo_url'].toString();
        }
      }
    } catch (_) {}
  }

  if (benCode.isEmpty && id.isNotEmpty) {
    try {
      final b = await supa.from('beneficiaries').select('beneficiary_code').eq('id', id).maybeSingle();
      if (b != null && b['beneficiary_code'] != null && b['beneficiary_code'].toString().isNotEmpty) {
        benCode = b['beneficiary_code'].toString();
      }
    } catch (_) {}
  }

  if (name.isEmpty) name = 'Beneficiary Member';
  if (phone.isEmpty) phone = '—';

  final res = {'name': name, 'phone': phone, 'benCode': benCode, 'photoUrl': photoUrl};
  _volBenDetailsCache[c.id] = res;
  return res;
}

Future<String> _benName(String id) async {
  if (_volNameCache.containsKey(id)) return _volNameCache[id]!;
  if (!_uuidRe.hasMatch(id)) return 'Beneficiary';
  try {
    final p = await supa
        .from('profiles')
        .select('full_name')
        .eq('id', id)
        .maybeSingle();
    final name = (p?['full_name'] ?? 'Beneficiary').toString();
    _volNameCache[id] = name;
    return name;
  } catch (_) {
    return 'Beneficiary';
  }
}

/// Hands on the ground — On Duty dashboard, Accept/Reject, journey status,
/// cash/UPI collection (deck slide 11/12).
class VolunteerHome extends StatefulWidget {
  final Profile profile;
  const VolunteerHome({super.key, required this.profile});
  @override
  State<VolunteerHome> createState() => _VolunteerHomeState();
}

class _VolunteerHomeState extends State<VolunteerHome> {
  int _tab = 0;
  Timer? _locTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initLocationServices();
    });
  }

  void _initLocationServices() async {}

  Future<void> _startBackground() async {}

  @override
  void dispose() {
    _locTimer?.cancel();
    super.dispose();
  }

  Future<void> _shareLocation() async {}

  @override
  Widget build(BuildContext context) {
    final pages = [
      _CasesTab(profile: widget.profile, onGoToHistory: () => setState(() => _tab = 1)),
      _HistoryTab(profile: widget.profile, onBackToHome: () => setState(() => _tab = 0)),
      DonationScreen(
        profile: widget.profile,
        isStaff: true,
        onBackToHome: () => setState(() => _tab = 0),
      ),
      NotificationsScreen(onBackToHome: () => setState(() => _tab = 0)),
    ];
    return DashboardBackScope(
      isHome: _tab == 0,
      onBackToHome: () => setState(() => _tab = 0),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        body: AppTabStack(index: _tab, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        type: BottomNavigationBarType.fixed,
        selectedFontSize: 11,
        unselectedFontSize: 10,
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.assignment_ind_rounded), label: 'My Cases'),
          BottomNavigationBarItem(
              icon: Icon(Icons.history_rounded), label: 'History'),
          BottomNavigationBarItem(
              icon: Icon(Icons.volunteer_activism_rounded), label: 'Donate'),
          BottomNavigationBarItem(
              icon: Icon(Icons.notifications_rounded), label: 'Alerts'),
        ],
      ),
      ),
    );
  }
}

bool _isOpen(String s) =>
    !['closed', 'discharged', 'cancelled', 'resolved', 'completed'].contains(s.toLowerCase().trim());

class _CasesTab extends StatefulWidget {
  final Profile profile;
  final VoidCallback? onGoToHistory;
  const _CasesTab({required this.profile, this.onGoToHistory});

  @override
  State<_CasesTab> createState() => _CasesTabState();
}

class _CasesTabState extends State<_CasesTab> {
  String _filter = 'all'; // 'all', 'new', 'ongoing', 'completed'
  String? _assignedHospital;
  Timer? _hospRefreshTimer;

  final ScrollController _chipScrollCtrl = ScrollController();
  final ScrollController _mainScrollCtrl = ScrollController();

  final GlobalKey _allChipKey = GlobalKey();
  final GlobalKey _newChipKey = GlobalKey();
  final GlobalKey _ongoingChipKey = GlobalKey();
  final GlobalKey _completedChipKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadHospital();
    _hospRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) => _loadHospital());
  }

  @override
  void dispose() {
    _hospRefreshTimer?.cancel();
    _chipScrollCtrl.dispose();
    _mainScrollCtrl.dispose();
    super.dispose();
  }

  void _setFilter(String val, {bool scrollMainToTop = false}) {
    setState(() => _filter = val);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (scrollMainToTop && _mainScrollCtrl.hasClients) {
        _mainScrollCtrl.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
      if (_chipScrollCtrl.hasClients) {
        GlobalKey? targetKey;
        if (val == 'all') targetKey = _allChipKey;
        else if (val == 'new') targetKey = _newChipKey;
        else if (val == 'ongoing') targetKey = _ongoingChipKey;
        else if (val == 'completed') targetKey = _completedChipKey;

        if (targetKey?.currentContext != null) {
          Scrollable.ensureVisible(
            targetKey!.currentContext!,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubic,
            alignment: val == 'completed' ? 1.0 : (val == 'all' ? 0.0 : 0.5),
          );
        } else {
          if (val == 'completed') {
            _chipScrollCtrl.animateTo(
              _chipScrollCtrl.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            );
          } else if (val == 'all') {
            _chipScrollCtrl.animateTo(
              0.0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            );
          }
        }
      }
    });
  }

  Future<void> _loadHospital() async {
    String? hn;
    final cleanP = (widget.profile.phone ?? '').replaceAll(RegExp(r'\D'), '');

    // 1. Query volunteers table (PRIMARY source of truth — always prefer live DB)
    try {
      final u = AuthService.user;
      final queryId = u?.id ?? widget.profile.id;
      final vRows = await supa.from('volunteers').select('hospital_id, hospital_name, volunteer_type').eq('id', queryId);
      if (vRows is List && vRows.isNotEmpty) {
        final vName = vRows.first['hospital_name']?.toString().trim();
        final hId = vRows.first['hospital_id']?.toString().trim();
        if (hId != null && hId.isNotEmpty && hId.toLowerCase() != 'unassigned') {
          final allH = await DataService.hospitals();
          final ids = hId.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
          final matches = allH.where((h) => ids.contains(h.id) || ids.contains(h.name.toLowerCase())).map((h) => h.name).toSet().toList();
          if (matches.isNotEmpty) {
            hn = matches.join(', ');
          } else if (vName != null && vName.isNotEmpty && vName.toLowerCase() != 'unassigned') {
            hn = vName;
          }
        } else if (vName != null && vName.isNotEmpty && vName.toLowerCase() != 'unassigned') {
          hn = vName;
        }
      }
    } catch (_) {}

    // 2. Query profiles table (secondary source — may have multi-hospital names saved by admin)
    if (hn == null || hn.isEmpty) {
      try {
        final u = AuthService.user;
        final queryId = u?.id ?? widget.profile.id;
        final pRows = await supa.from('profiles').select('hospital_id, hospital_name').eq('id', queryId);
        if (pRows is List && pRows.isNotEmpty) {
          final pHId = pRows.first['hospital_id']?.toString().trim();
          final pHName = pRows.first['hospital_name']?.toString().trim();
          if (pHId != null && pHId.isNotEmpty && pHId.toLowerCase() != 'unassigned') {
            final allH = await DataService.hospitals();
            final ids = pHId.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
            final matches = allH.where((h) => ids.contains(h.id) || ids.contains(h.name.toLowerCase())).map((h) => h.name).toSet().toList();
            if (matches.isNotEmpty) {
              hn = matches.join(', ');
            } else if (pHName != null && pHName.isNotEmpty) {
              hn = pHName;
            }
          } else if (pHName != null && pHName.isNotEmpty && pHName.toLowerCase() != 'unassigned') {
            hn = pHName;
          }
        }
      } catch (_) {}
    }

    // 3. Fallback to local cache only if DB returned nothing
    if ((hn == null || hn.isEmpty) && cleanP.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final savedHn = prefs.getString('saved_assigned_hospital_name_$cleanP');
        if (savedHn != null && savedHn.isNotEmpty) {
          hn = savedHn;
        }
      } catch (_) {}
    }

    // 4. Last resort: profile model or recent cases
    if (hn == null || hn.isEmpty) {
      hn = widget.profile.hospitalName;
    }
    if (hn == null || hn.isEmpty) {
      try {
        final u = AuthService.user;
        final queryId = u?.id ?? widget.profile.id;
        final cRows = await supa
            .from('sos_cases')
            .select('hospital_id, hospital_name')
            .eq('assigned_volunteer_id', queryId)
            .order('triggered_at', ascending: false)
            .limit(3);
        if (cRows is List && cRows.isNotEmpty) {
          for (final r in cRows) {
            final hName = r['hospital_name']?.toString();
            final hId = r['hospital_id']?.toString();
            if (hName != null && hName.isNotEmpty) {
              hn = hName;
              break;
            } else if (hId != null && hId.isNotEmpty) {
              final allH = await DataService.hospitals();
              final match = allH.where((h) => h.id == hId || h.name.toLowerCase() == hId.toLowerCase());
              if (match.isNotEmpty) {
                hn = match.first.name;
                break;
              }
            }
          }
        }
      } catch (_) {}
    }

    // Update local cache with fresh DB result
    if (hn != null && hn.isNotEmpty && cleanP.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('saved_assigned_hospital_name_$cleanP', hn);
      } catch (_) {}
    }

    if (mounted && hn != _assignedHospital) {
      setState(() => _assignedHospital = hn);
    }
  }


  Future<void> _openVolunteerProfileModal() async {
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

    String selectedPhoto = current.photoUrl ?? '';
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
                        'Field Executive Profile',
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
                  const SizedBox(height: 14),
                  Center(
                    child: Stack(
                      children: [
                        InitialsAvatar(
                          name: current.fullName,
                          photoUrl: selectedPhoto,
                          radius: 42,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: InkWell(
                            onTap: () async {
                              final img = await ImagePickerHelper.pickAndUploadImage();
                              if (img != null && img.isNotEmpty) {
                                setModalState(() => selectedPhoto = img);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.navy,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Name (Read Only)
                  TextField(
                    controller: TextEditingController(text: current.fullName),
                    readOnly: true,
                    decoration: const InputDecoration(
                      labelText: 'Full Name (Verified Name)',
                      prefixIcon: Icon(Icons.person_outline),
                      helperText: 'Name cannot be changed for security & identity verification',
                      helperStyle: TextStyle(fontSize: 11, color: AppColors.textGrey),
                      filled: true,
                      fillColor: Color(0xFFF1F5F9),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Contact Information',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number *',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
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
                  const SizedBox(height: 10),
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
                  const Text('Assigned Hospital Hubs',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.navy)),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (_) {
                      final rawHosp = (_assignedHospital != null && _assignedHospital!.isNotEmpty)
                          ? _assignedHospital!
                          : (current.hospitalName ?? 'Coimbatore General Pool');
                      final hubs = rawHosp.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
                      final isMulti = hubs.length > 1;
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.local_hospital_rounded, color: AppColors.red, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    isMulti ? 'Assigned Hospital Hubs (${hubs.length})' : 'Assigned Hospital Hub',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.navy),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: hubs.map((h) => Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.navy.withValues(alpha: 0.2)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 13),
                                    const SizedBox(width: 6),
                                    Text(
                                      h,
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                                    ),
                                  ],
                                ),
                              )).toList(),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Assigned by Admin / Coordinator',
                              style: TextStyle(fontSize: 11, color: AppColors.textGrey, fontStyle: FontStyle.italic),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  // Password Change Section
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
                              child: Text(showPwdSection ? 'Hide' : 'Update Password', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ],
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
                  SizedBox(
                    width: double.infinity,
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
                                  if (selectedPhoto.isNotEmpty) 'photo_url': selectedPhoto,
                                };
                                await supa.from('profiles').update(updates).eq('id', current.id);

                                if (showPwdSection && newPwdCtrl.text.isNotEmpty) {
                                  await AuthService.changePassword(newPwdCtrl.text.trim());
                                }

                                try {
                                  final prefs = await SharedPreferences.getInstance();
                                  if (selectedPhoto.isNotEmpty) {
                                    await prefs.setString('saved_profile_photo_$p', selectedPhoto);
                                  }
                                } catch (_) {}

                                if (mounted) {
                                  Navigator.pop(sheetCtx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Field Executive profile & settings saved! 🎉')),
                                  );
                                  _loadHospital();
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
    final defaultHosp = _assignedHospital ?? widget.profile.hospitalName ?? (widget.profile.phone == '9500011111' || widget.profile.phone == '9500022222' ? 'PSG Hospitals' : null);

    return CaseStreamBuilder(
      stream: SosService.volunteerCasesStream(
        userId: widget.profile.id,
        userPhone: widget.profile.phone,
        userName: widget.profile.fullName,
      ),
      initialData: SosService.filterVolunteerCases(
        SosService.cachedLiveQueue,
        userId: widget.profile.id,
        userPhone: widget.profile.phone,
        userName: widget.profile.fullName,
      ),
      builder: (context, snap) {
        final all = snap.data ?? [];
        final open = all.where((c) => _isOpen(c.status)).toList();

        // 1. Newly Assigned by Coordinator directly to this Volunteer (must be accepted by FE)
        final newly = open
            .where((c) => c.status == 'volunteer_assigned' || c.status == 'pending' || c.status == 'triggered')
            .toList()..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

        // 2. Ongoing cases actively being handled (accepted and in progress)
        final ongoing = open
            .where((c) => c.status != 'volunteer_assigned' && c.status != 'pending' && c.status != 'triggered')
            .toList()..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

        // 3. Completed / Discharged
        final done = all.where((c) => !_isOpen(c.status)).toList()..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

        final activeCaseHosp = (open.isNotEmpty && open.first.hospitalName != null && open.first.hospitalName!.isNotEmpty)
            ? open.first.hospitalName!
            : '';
        final displayHosp = activeCaseHosp.isNotEmpty ? activeCaseHosp : defaultHosp;

        final showNew = _filter == 'all' || _filter == 'new';
        final showOngoing = _filter == 'all' || _filter == 'ongoing';
        final showDone = _filter == 'completed';

        return ListView(
          controller: _mainScrollCtrl,
          padding: EdgeInsets.zero,
          children: [
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
            child: SafeArea(
              bottom: false,
              child: Column(children: [
                Row(children: [
                  InkWell(
                    onTap: _openVolunteerProfileModal,
                    borderRadius: BorderRadius.circular(20),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.all(1),
                        child: ClipOval(
                          child: InitialsAvatar(
                            name: widget.profile.fullName,
                            photoUrl: widget.profile.photoUrl,
                            radius: 19,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: _openVolunteerProfileModal,
                      borderRadius: BorderRadius.circular(8),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (widget.profile.volunteerType == 'salaried' ||
                                      widget.profile.role.toLowerCase().contains('exec') ||
                                      widget.profile.role.toLowerCase().contains('field') ||
                                      widget.profile.fullName.toLowerCase().contains('field executive'))
                                  ? 'Field Executive'
                                  : 'Volunteer',
                              style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                      widget.profile.fullName
                                          .replaceAll(RegExp(r'\s*\(.*?\)'), '')
                                          .trim(),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.edit, color: Colors.white70, size: 13),
                              ],
                            ),
                          ]),
                    ),
                  ),
                  InkWell(
                    onTap: _openVolunteerProfileModal,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                          color: AppColors.green.withValues(alpha: .25),
                          borderRadius: BorderRadius.circular(14)),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: AppColors.green, size: 7),
                          SizedBox(width: 4),
                          Text('ON DUTY',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'View Profile',
                      onPressed: _openVolunteerProfileModal,
                      icon: const Icon(Icons.account_circle_outlined, color: Colors.white70, size: 22)),
                  const SizedBox(width: 4),
                  IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () async {
                        if (!await logoutWithProgress(context, beforeLogout: BgLocation.stop)) return;
                        if (context.mounted) {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                            (route) => false,
                          );
                        }
                      },
                      icon: const Icon(Icons.logout, color: Colors.white70, size: 20)),
                ]),
                Builder(
                  builder: (context) {
                    final hubDisplayText = defaultHosp ?? widget.profile.hospitalName ?? (activeCaseHosp.isNotEmpty ? activeCaseHosp : '');
                    if (hubDisplayText.isEmpty) return const SizedBox.shrink();
                    final hubs = hubDisplayText.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
                    final isMulti = hubs.length > 1;
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white.withValues(alpha: .2)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.local_hospital_rounded, color: AppColors.gold, size: 15),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                hubs.join('  •  '),
                                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.green.withValues(alpha: .3),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isMulti ? 'ACTIVE HUBS (${hubs.length})' : 'ACTIVE HUB',
                                style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                Row(children: [
                  StatPill(
                      value: '${newly.length}',
                      label: 'Assigned',
                      valueColor: AppColors.red,
                      onTap: () => _setFilter('new')),
                  StatPill(
                      value: '${ongoing.length}',
                      label: 'Ongoing',
                      valueColor: AppColors.gold,
                      onTap: () => _setFilter('ongoing')),
                  StatPill(
                      value: '${done.length}',
                      label: 'Done',
                      valueColor: AppColors.green,
                      onTap: () => _setFilter('completed')),
                ]),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: AppColors.navy,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.add_task_rounded, size: 18, color: AppColors.navy),
                    label: Text(
                      widget.profile.isFieldExec
                          ? '+ Create Request / Register Beneficiary'
                          : '+ Create Care Request',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    onPressed: () async {
                      final newCase = await CreateRequestDialog.show(
                        context,
                        currentProfile: widget.profile,
                        isFieldExec: widget.profile.isFieldExec,
                        onRequestCreated: () {
                          SosService.refreshLiveQueueNow();
                          if (mounted) setState(() {});
                        },
                      );
                      if (newCase != null && mounted) {
                        SosService.refreshLiveQueueNow();
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: const Color(0xFF16A34A),
                            behavior: SnackBarBehavior.floating,
                            content: Row(
                              children: [
                                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Request ${newCase.displayCaseNumber} routed to Coordinator for allocation.',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Dashboard Filter Chips
                  SingleChildScrollView(
                    controller: _chipScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(children: [
                      _chip('All Active (${open.length})', 'all', key: _allChipKey),
                      const SizedBox(width: 6),
                      _chip('Assigned (${newly.length})', 'new', key: _newChipKey),
                      const SizedBox(width: 6),
                      _chip('Ongoing (${ongoing.length})', 'ongoing', key: _ongoingChipKey),
                      const SizedBox(width: 6),
                      _chip('Completed (${done.length})', 'completed', key: _completedChipKey),
                      const SizedBox(width: 8),
                    ]),
                  ),
                  const SizedBox(height: 14),

                  if (snap.connectionState == ConnectionState.waiting && !SosService.hasFetchedLiveQueueOnce && all.isEmpty)
                    const Padding(
                        padding: EdgeInsets.only(top: 30),
                        child: Center(child: AppProgressIndicator())),

                  if (showNew && newly.isNotEmpty) ...[
                    const SectionTitle('Assigned to You'),
                    const SizedBox(height: 8),
                    for (final c in newly) _NewAssignmentCard(c: c),
                    const SizedBox(height: 12),
                  ],

                  if (newly.isEmpty && ongoing.isEmpty && _filter != 'completed' && (SosService.hasFetchedLiveQueueOnce || all.isNotEmpty || snap.hasData))
                    InfoCard(
                        child: Row(children: const [
                      Icon(Icons.verified_user, color: AppColors.green),
                      SizedBox(width: 10),
                      Expanded(
                          child: Text(
                              'No pending requests. You are on standby 🙏')),
                    ])),

                  if (showOngoing && ongoing.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const SectionTitle('Ongoing Cases'),
                    const SizedBox(height: 8),
                    for (final c in ongoing) _OngoingCase(c: c),
                  ],

                  if (showDone) ...[
                    if (done.isNotEmpty) ...[
                      const SectionTitle('Completed & Discharged Cases'),
                      const SizedBox(height: 8),
                      for (final c in done) _DoneTile(c: c),
                    ] else ...[
                      const SizedBox(height: 16),
                      InfoCard(
                        child: Row(children: const [
                          Icon(Icons.task_alt_rounded, color: AppColors.green),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text('No completed cases found for your profile yet.'),
                          ),
                        ]),
                      ),
                    ],
                  ] else if (done.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(child: SectionTitle('Recently Completed')),
                        TextButton(
                          onPressed: () => _setFilter('completed', scrollMainToTop: true),
                          child: const Text('View All Completed →',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.navy)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final c in done.take(3)) _DoneTile(c: c),
                  ],
                ]),
          ),
        ]);
      },
    );
  }

  Widget _chip(String label, String val, {Key? key}) {
    final active = _filter == val;
    return ChoiceChip(
      key: key,
      showCheckmark: false,
      label: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          color: active ? Colors.white : AppColors.navy,
          fontWeight: FontWeight.w600,
        ),
      ),
      selected: active,
      selectedColor: AppColors.navy,
      backgroundColor: Colors.white,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: active ? AppColors.navy : AppColors.border),
      ),
      onSelected: (_) => _setFilter(val),
    );
  }
}



class _NewAssignmentCard extends StatelessWidget {
  final SosCase c;
  const _NewAssignmentCard({required this.c});
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, String>>(
      future: _fetchVolBenDetails(c.beneficiaryId, c),
      builder: (context, s) {
        final benName = s.data?['name'] ?? c.beneficiaryName;
        final benPhone = s.data?['phone'] ?? c.beneficiaryPhone;
        final benCode = s.data?['benCode'] ?? c.beneficiaryCode;
        final benPhoto = s.data?['photoUrl'] ?? c.beneficiaryPhotoUrl;

        String hospName = (c.hospitalName ?? '').trim();
        if (hospName.isEmpty && c.raw['hospital_name'] != null) {
          hospName = c.raw['hospital_name'].toString().trim();
        }
        if (hospName.isEmpty && (c.notes ?? '').contains('Hospital:')) {
          hospName = c.notes!.split('Hospital:')[1].split('|')[0].trim();
        }
        if (hospName.isEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others') {
          hospName = 'PSG Hospitals';
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.red.withValues(alpha: .35)),
            boxShadow: const [
              BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2))
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // ── TOP ALIGNED: Hospital Banner ──
            if (hospName.isNotEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others') ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFBFDBFE), width: 0.8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.local_hospital_rounded, size: 13, color: Color(0xFF1D4ED8)),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        hospName,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E3A8A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                  ],
                ),
              ),
            ],
            Row(children: [
              InitialsAvatar(
                name: benName,
                photoUrl: benPhoto.isNotEmpty ? benPhoto : null,
                radius: 18,
                bg: AppColors.red.withOpacity(0.12),
                fg: AppColors.red,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        benName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppColors.navy),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (benCode.isNotEmpty)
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
                                    benCode,
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.navy, fontFamily: 'monospace'),
                                  ),
                                ],
                              ),
                            ),
                          if (benPhone.isNotEmpty && benPhone != '—' && !benPhone.toUpperCase().startsWith('BEN-'))
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.phone_rounded, size: 11, color: AppColors.textGrey),
                                const SizedBox(width: 3),
                                Text(
                                  benPhone,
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
                        ],
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 3,
                        children: [
                          Text('${c.displayCaseNumber} · Assigned',
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.textGrey)),
                          if (!(hospName.isNotEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others'))
                            ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                        ],
                      ),
                    ]),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const TagBadge('Urgent', AppColors.red),
                  if (benPhone.isNotEmpty && benPhone != '—') ...[
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () => launchUrl(Uri.parse('tel:$benPhone')),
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
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                const Icon(Icons.access_time, size: 14, color: AppColors.navy),
                const SizedBox(width: 6),
                Text('Triggered ${DateFormat('hh:mm a').format(c.triggeredAt)}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
              ]),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.green,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: const Size.fromHeight(38)),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Accept', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  onPressed: () async {
                    final latest = await SosService.getCaseById(c.id);
                    if (latest != null && !_isOpen(latest.status)) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('This request has already been completed.')),
                        );
                      }
                      SosService.refreshLiveQueueNow();
                      return;
                    }
                    try {
                      await SosService.addUpdate(c.id, 'ambulance_dispatched',
                          note: 'Field Executive accepted the request');
                    } catch (_) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Acceptance could not be saved. Please try again.')));
                      return;
                    }
                    SosService.refreshLiveQueueNow();
                    if (context.mounted) {
                      final acceptedCase = c.copyWith(status: 'ambulance_dispatched');
                      await Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => CaseDetailScreen(sosCase: acceptedCase, canUpdate: true)));
                      SosService.refreshLiveQueueNow();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: const Size.fromHeight(38),
                      side: const BorderSide(color: AppColors.red)),
                  onPressed: () async {
                    try {
                      await SosService.addUpdate(c.id, 'secretary_notified',
                          note: 'Volunteer unavailable — needs reassignment');
                    } catch (_) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Reassignment request could not be saved. Please try again.')));
                      return;
                    }
                    SosService.refreshLiveQueueNow();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Sent back to coordinator for reassignment.')));
                    }
                  },
                  child: const Text('Reject',
                      style: TextStyle(color: AppColors.red, fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]),
        );
      },
    );
  }
}

class _OngoingCase extends StatelessWidget {
  final SosCase c;
  const _OngoingCase({required this.c});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FutureBuilder<Map<String, String>>(
          future: _fetchVolBenDetails(c.beneficiaryId, c),
          builder: (context, s) {
            final benName = s.data?['name'] ?? c.beneficiaryName;
            final benPhone = s.data?['phone'] ?? c.beneficiaryPhone;
            final benPhoto = s.data?['photoUrl'] ?? c.beneficiaryPhotoUrl;

            String hospName = (c.hospitalName ?? '').trim();
            if (hospName.isEmpty && c.raw['hospital_name'] != null) {
              hospName = c.raw['hospital_name'].toString().trim();
            }
            if (hospName.isEmpty && (c.notes ?? '').contains('Hospital:')) {
              hospName = c.notes!.split('Hospital:')[1].split('|')[0].trim();
            }
            if (hospName.isEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others') {
              hospName = 'PSG Hospitals';
            }

            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CaseDetailScreen(sosCase: c, canUpdate: true))),
              child: InfoCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  InitialsAvatar(
                      radius: 18,
                      name: benName,
                      photoUrl: benPhoto.isNotEmpty ? benPhoto : null,
                      bg: AppColors.gold.withValues(alpha: .18),
                      fg: AppColors.navy),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hospName.isNotEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others') ...[
                            Row(
                              children: [
                                const Icon(Icons.local_hospital_rounded, size: 12, color: Color(0xFF1E40AF)),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    hospName,
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF1E40AF)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                          ],
                          Text(
                            benName,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: AppColors.navy),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (benPhone.isNotEmpty && benPhone != '—')
                            Text(
                              'Mobile: $benPhone',
                              style: const TextStyle(fontSize: 11, color: AppColors.textDark, fontWeight: FontWeight.w600),
                            ),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 3,
                            children: [
                              Text(c.displayCaseNumber,
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.textGrey),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                              (caseStatusLabels[c.status] ?? c.status)
                                  .split('·')
                                  .first
                                  .trim(),
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.textGrey),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ]),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusChip(status: c.status),
                      if (benPhone.isNotEmpty && benPhone != '—') ...[
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () => launchUrl(Uri.parse('tel:$benPhone')),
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
              ),
            );
          },
        ),
      );
}

class _DoneTile extends StatelessWidget {
  final SosCase c;
  const _DoneTile({required this.c});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FutureBuilder<Map<String, String>>(
          future: _fetchVolBenDetails(c.beneficiaryId, c),
          builder: (context, s) {
            final benName = s.data?['name'] ?? c.beneficiaryName;
            final benPhone = s.data?['phone'] ?? c.beneficiaryPhone;

            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CaseDetailScreen(sosCase: c, canUpdate: false))),
              child: InfoCard(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(0xFFE8F5E9),
                      child: Icon(Icons.check, color: AppColors.green, size: 18)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          benName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.navy),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (benPhone.isNotEmpty && benPhone != '—')
                          Text('Phone: $benPhone', style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                        Text(c.displayCaseNumber, style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
                      ],
                    ),
                  ),
                  Text(DateFormat('dd MMM').format(c.triggeredAt),
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textGrey)),
                ]),
              ),
            );
          },
        ),
      );
}

/// ── Journey / navigation screen ──
class JourneyScreen extends StatelessWidget {
  final SosCase sosCase;
  const JourneyScreen({super.key, required this.sosCase});

  @override
  Widget build(BuildContext context) {
    return CaseDetailScreen(sosCase: sosCase, canUpdate: true);
  }
}

class _LegacyJourneyScreenState extends StatefulWidget {
  final SosCase sosCase;
  const _LegacyJourneyScreenState({required this.sosCase});

  @override
  State<_LegacyJourneyScreenState> createState() => _LegacyJourneyScreenStateImpl();
}

class _LegacyJourneyScreenStateImpl extends State<_LegacyJourneyScreenState> {
  bool _hasPhoto = false;
  String _selectedStage = 'reached_hospital';
  final _notesCtrl = TextEditingController();

  final Map<String, String> _stages = {
    'reached_hospital': 'Reached Hospital',
    'under_treatment': 'Under Treatment',
    'discharged': 'Discharged',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Column(children: [
        NavyHeader(
          padding: const EdgeInsets.fromLTRB(8, 4, 18, 18),
          child: SafeArea(
            bottom: false,
            child: Column(children: [
              Row(children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  },
                ),
                const Expanded(
                  child: Text('Live Incident Tracking',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 40),
              ]),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TagBadge(widget.sosCase.displayCaseNumber, AppColors.gold),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                      color: AppColors.green.withValues(alpha: .25),
                      borderRadius: BorderRadius.circular(20)),
                  child: const Text('● Live Tracking ON',
                      style: TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ]),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.person, color: Colors.white70, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      '${widget.sosCase.beneficiaryName}${widget.sosCase.beneficiaryPhone.isNotEmpty && widget.sosCase.beneficiaryPhone != "—" ? " · ${widget.sosCase.beneficiaryPhone}" : ""}',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    if (widget.sosCase.beneficiaryPhone.isNotEmpty && widget.sosCase.beneficiaryPhone != "—") ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => launchUrl(Uri.parse('tel:${widget.sosCase.beneficiaryPhone}')),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: const Color(0xFF16A34A), borderRadius: BorderRadius.circular(6)),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.call, color: Colors.white, size: 11),
                              SizedBox(width: 3),
                              Text('Call', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ]),
          ),
        ),
        Expanded(child: CaseDetailScreen(sosCase: widget.sosCase, embedded: true)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: CaseStreamBuilder(
              stream: SosService.liveQueueStream(),
              initialData: SosService.cachedLiveQueue,
              builder: (context, snap) {
                final matches = (snap.data ?? []).where((c) => c.id == widget.sosCase.id);
                final currentCase = matches.isEmpty ? widget.sosCase : matches.first;
                final isClosedOrDischarged = ['closed', 'discharged', 'resolved', 'cancelled'].contains(currentCase.status.toLowerCase());

                if (isClosedOrDischarged) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF16A34A), width: 1.5),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Case Discharged & Completed ✓',
                          style: TextStyle(
                            color: Color(0xFF15803D),
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.red),
                          icon: const Icon(Icons.edit_note, size: 18),
                          label: const Text('Update Status & Proof',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                          onPressed: () => _openStatusUpdateSheet(context),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ]),
    );
  }

  void _openStatusUpdateSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Update Status & Upload Proof',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textDark)),
              const SizedBox(height: 16),
              // Dropdown for stages
              DropdownButtonFormField<String>(
                value: _selectedStage,
                decoration: const InputDecoration(labelText: 'Next Stage'),
                items: _stages.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value.split('·').first.trim()))).toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => _selectedStage = val);
                },
              ),
              const SizedBox(height: 16),
              // Photo Proof Simulator
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      setModalState(() {
                        _hasPhoto = true;
                      });
                    },
                    icon: const Icon(Icons.camera_alt, color: AppColors.red),
                    label: const Text('Take Photo Proof', style: TextStyle(color: AppColors.red)),
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.red)),
                  ),
                  const SizedBox(width: 14),
                  if (_hasPhoto)
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.green, width: 2),
                        image: const DecorationImage(
                          image: AssetImage('assets/images/logo.png'), // mock thumbnail
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              // Notes
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Case Notes / Remarks',
                  hintText: 'e.g. Beneficiary is stable, reaching admission counter...',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () async {
                  Navigator.pop(sheet);
                  String noteText = _notesCtrl.text.trim();
                  if (_hasPhoto) {
                    noteText += ' [Photo proof uploaded]';
                  }
                  try {
                    await SosService.addUpdate(widget.sosCase.id, _selectedStage, note: noteText.isNotEmpty ? noteText : null);
                  } catch (_) {
                    if (context.mounted) {
                      AppPopup.showError(
                        context,
                        title: 'Update Failed',
                        message: 'Status could not be saved. Please try again.',
                      );
                    }
                    return;
                  }
                  if (context.mounted) {
                    Navigator.of(context).maybePop();
                    AppPopup.showSuccess(
                      context,
                      title: 'Status Updated',
                      message: 'Status updated & nominee notified successfully! ✓',
                    );
                  }
                },
                child: const Text('Submit Update'),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

void _logout(BuildContext context) async {
  if (!await logoutWithProgress(context, beforeLogout: BgLocation.stop)) return;
  if (context.mounted) {
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }
}



/// ── Case History Tab ──
class _HistoryTab extends StatefulWidget {
  final Profile profile;
  final VoidCallback? onBackToHome;
  const _HistoryTab({required this.profile, this.onBackToHome});

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  String _searchQuery = '';
  String _filterStatus = 'all';
  String _dateFilter = 'all'; // 'all', 'today', 'week', 'custom'
  DateTime? _customDate;

  @override
  Widget build(BuildContext context) {
    return CaseStreamBuilder(
      stream: SosService.volunteerCasesStream(
        userId: widget.profile.id,
        userPhone: widget.profile.phone,
        userName: widget.profile.fullName,
      ),
      initialData: SosService.filterVolunteerCases(
        SosService.cachedLiveQueue,
        userId: widget.profile.id,
        userPhone: widget.profile.phone,
        userName: widget.profile.fullName,
      ).where((c) => !_isOpen(c.status)).toList(),
      builder: (context, snap) {
        final all = snap.data ?? [];
        final historyCases = all.where((c) => !_isOpen(c.status)).toList()..sort((a, b) => b.triggeredAt.compareTo(a.triggeredAt));

        final dischargedCount = historyCases.where((c) => c.status.toLowerCase() == 'discharged').length;
        final completedCount = historyCases.where((c) => ['completed', 'closed', 'resolved'].contains(c.status.toLowerCase())).length;

        final filtered = historyCases.where((c) {
          final matchesSearch = (c.displayCaseNumber).toLowerCase().contains(_searchQuery.toLowerCase()) ||
              (c.beneficiaryName).toLowerCase().contains(_searchQuery.toLowerCase());

          bool matchesStatus = true;
          if (_filterStatus == 'discharged') {
            matchesStatus = c.status.toLowerCase() == 'discharged';
          } else if (_filterStatus == 'completed' || _filterStatus == 'closed') {
            matchesStatus = ['completed', 'closed', 'resolved'].contains(c.status.toLowerCase());
          }

          bool matchesDate = true;
          final now = DateTime.now();
          if (_dateFilter == 'today') {
            matchesDate = c.triggeredAt.year == now.year &&
                c.triggeredAt.month == now.month &&
                c.triggeredAt.day == now.day;
          } else if (_dateFilter == 'week') {
            matchesDate = c.triggeredAt.isAfter(now.subtract(const Duration(days: 7)));
          } else if (_dateFilter == 'custom' && _customDate != null) {
            matchesDate = c.triggeredAt.year == _customDate!.year &&
                c.triggeredAt.month == _customDate!.month &&
                c.triggeredAt.day == _customDate!.day;
          }

          return matchesSearch && matchesStatus && matchesDate;
        }).toList();

        return Column(children: [
          NavyHeader(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    if (widget.onBackToHome != null) ...[
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: widget.onBackToHome,
                      ),
                      const SizedBox(width: 10),
                    ],
                    const Icon(Icons.history_rounded, color: Colors.white, size: 22),
                    const SizedBox(width: 10),
                    const Text('Case History',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 6),
                  Text('${historyCases.length} Total Handled Cases',
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(children: [
              // Search Bar
              TextField(
                onChanged: (val) => setState(() => _searchQuery = val),
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Search case number (e.g. REQ-2026-0003)',
                  prefixIcon: Icon(Icons.search, size: 18),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),

              // Status Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(children: [
                  _filterChip('All (${historyCases.length})', 'all'),
                  const SizedBox(width: 6),
                  _filterChip('Discharged ($dischargedCount)', 'discharged'),
                  const SizedBox(width: 6),
                  _filterChip('Completed ($completedCount)', 'completed'),
                ]),
              ),
              const SizedBox(height: 8),

              // Date Filter Chips (Custom sleek container chips, removed Today)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _dateChip('All Dates', 'all'),
                  const SizedBox(width: 6),
                  _dateChip('Last 7 Days', 'week'),
                  const SizedBox(width: 6),
                  _selectDateChip(),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      _dateFilter != 'all'
                          ? 'No case history found for selected date.'
                          : (_filterStatus == 'completed' || _filterStatus == 'closed'
                              ? 'No completed cases found for your profile yet.'
                              : (_filterStatus == 'discharged'
                                  ? 'No discharged cases found for your profile yet.'
                                  : 'No case history found for your profile.')),
                      style: const TextStyle(color: AppColors.textGrey, fontSize: 13),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final c = filtered[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => CaseDetailScreen(sosCase: c))),
                          child: InfoCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(children: [
                              const CircleAvatar(
                                  radius: 16,
                                  backgroundColor: Color(0xFFE8F5E9),
                                  child: Icon(Icons.task_alt_rounded, color: AppColors.green, size: 18)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FutureBuilder<Map<String, String>>(
                                  future: _fetchVolBenDetails(c.beneficiaryId, c),
                                  builder: (context, s) {
                                    final benName = s.data?['name'] ?? c.beneficiaryName;
                                    final benPhone = s.data?['phone'] ?? c.beneficiaryPhone;

                                    String hospName = (c.hospitalName ?? '').trim();
                                    if (hospName.isEmpty && c.raw['hospital_name'] != null) {
                                      hospName = c.raw['hospital_name'].toString().trim();
                                    }
                                    if (hospName.isEmpty && (c.notes ?? '').contains('Hospital:')) {
                                      hospName = c.notes!.split('Hospital:')[1].split('|')[0].trim();
                                    }
                                    if (hospName.isEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others') {
                                      hospName = 'PSG Hospitals';
                                    }

                                    return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (hospName.isNotEmpty && c.serviceType != 'Tele Consultation' && c.serviceType != 'Others') ...[
                                            Row(
                                              children: [
                                                const Icon(Icons.local_hospital_rounded, size: 12, color: Color(0xFF1E40AF)),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    hospName,
                                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF1E40AF)),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                          ],
                                          Text(
                                              benName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                  color: AppColors.navy)),
                                          if (benPhone.isNotEmpty && benPhone != '—')
                                            Text(
                                              'Phone: $benPhone',
                                              style: const TextStyle(fontSize: 11.5, color: AppColors.navy, fontWeight: FontWeight.w500),
                                            ),
                                           Wrap(
                                             crossAxisAlignment: WrapCrossAlignment.center,
                                             spacing: 6,
                                             runSpacing: 3,
                                             children: [
                                               Text(c.displayCaseNumber,
                                                   style: const TextStyle(
                                                       fontSize: 11.5,
                                                       color: AppColors.textGrey)),
                                               ServiceTypeBadge(serviceType: c.serviceType, isCompact: true),
                                             ],
                                           ),
                                           Text(
                                               'Handled on ${DateFormat('dd MMM yyyy · hh:mm a').format(c.triggeredAt)}',
                                               style: const TextStyle(
                                                   fontSize: 11, color: AppColors.textGrey)),
                                         ]);
                                   },
                                 ),
                               ),
                               const SizedBox(width: 8),
                               StatusChip(status: c.status),
                             ]),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]);
      },
    );
  }

  Widget _filterChip(String label, String value) {
    final active = _filterStatus == value;
    return ChoiceChip(
      showCheckmark: false,
      label: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          color: active ? Colors.white : AppColors.navy,
          fontWeight: FontWeight.w600,
        ),
      ),
      selected: active,
      selectedColor: AppColors.navy,
      backgroundColor: Colors.white,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: active ? AppColors.navy : AppColors.border),
      ),
      onSelected: (_) => setState(() => _filterStatus = value),
    );
  }

  Widget _dateChip(String label, String value) {
    final active = _dateFilter == value;
    return GestureDetector(
      onTap: () => setState(() {
        _dateFilter = value;
        if (value != 'custom') _customDate = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? AppColors.navy : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: active ? Colors.white : AppColors.navy,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _selectDateChip() {
    final active = _dateFilter == 'custom';
    final label = _customDate == null
        ? 'Select Date'
        : DateFormat('dd MMM yyyy').format(_customDate!);
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: _customDate ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
        );
        if (picked != null) {
          setState(() {
            _customDate = picked;
            _dateFilter = 'custom';
          });
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? AppColors.navy : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_month_rounded,
                size: 14, color: active ? Colors.white : AppColors.navy),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: active ? Colors.white : AppColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


