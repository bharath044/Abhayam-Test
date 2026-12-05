import '../core/async_ui.dart';
import 'awaiting_allocation_banner.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../core/case_edit_store.dart';
import 'live_tracking_screen.dart';
import 'secretary/secretary_home.dart' show AssignVolunteerScreen;
import 'secretary/case_appointment_widgets.dart';

/// Live progress: reliable one-time REST fetch of case_updates, then live
/// updates via the realtime stream. Avoids the "stuck loading" that happened
/// when the realtime snapshot did not arrive.
class _LiveProgress extends StatefulWidget {
  final String caseId;
  final String? serviceType;
  final String? initialStatus;
  final DateTime? triggeredAt;
  final String? notes;
  const _LiveProgress({
    super.key,
    required this.caseId,
    this.serviceType,
    this.initialStatus,
    this.triggeredAt,
    this.notes,
  });

  @override
  State<_LiveProgress> createState() => _LiveProgressState();
}

class _LiveProgressState extends State<_LiveProgress> {
  List<CaseUpdate> _updates = [];
  bool _loaded = false;
  Timer? _poller;
  bool _fetching = false;

  @override
  void initState() {
    super.initState();
    _fetch();
    _poller = Timer.periodic(const Duration(seconds: 6), (_) => _fetch());
  }

  @override
  void didUpdateWidget(covariant _LiveProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.caseId != widget.caseId) {
      _updates.clear();
      _loaded = false;
      _fetch();
    } else if (oldWidget.notes != widget.notes ||
        oldWidget.initialStatus != widget.initialStatus) {
      _fetch();
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _fetch() async {
    if (_fetching) return;
    _fetching = true;
    try {
      final list = await SosService.getCaseUpdates(widget.caseId);
      if (mounted) {
        final oldSig = _updates.map((u) => '${u.id}_${u.status}_${u.note}').join('|');
        final newSig = list.map((u) => '${u.id}_${u.status}_${u.note}').join('|');
        if (newSig != oldSig || !_loaded) {
          setState(() {
            if (list.isNotEmpty || !_loaded) _updates = list;
            _loaded = true;
          });
        }
      }
    } finally {
      _fetching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded && _updates.isEmpty) {
      return const SizedBox(
        height: 100,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: AppProgressIndicator(strokeWidth: 2, color: AppColors.navy),
          ),
        ),
      );
    }

    var displayUpdates = List<CaseUpdate>.from(_updates);
    if (displayUpdates.isEmpty) {
      displayUpdates = [
        CaseUpdate(
          id: 'upd-1',
          caseId: widget.caseId,
          status: widget.initialStatus ?? 'triggered',
          note: 'Service request initiated',
          createdAt: widget.triggeredAt ?? DateTime.now(),
        ),
      ];
    }

    if (widget.notes != null && widget.notes!.contains('[Reopened on ')) {
      final reopenMatches = RegExp(r'\[Reopened on ([^:]+:[^:]+(?:\s*[APap][Mm])?):\s*([^\]]*)\]')
          .allMatches(widget.notes!)
          .toList();
      final existingReopenCount = displayUpdates.where((u) =>
          u.status == 'reopened' ||
          (u.note != null && u.note!.toLowerCase().contains('request reopened'))).length;

      if (reopenMatches.length > existingReopenCount) {
        for (var i = existingReopenCount; i < reopenMatches.length; i++) {
          final m = reopenMatches[i];
          final timeStr = m.group(1)?.trim();
          final reason = m.group(2)?.trim();
          DateTime reopenTime = DateTime.now();
          if (timeStr != null) {
            try {
              reopenTime = DateFormat('dd/MM/yyyy hh:mm a').parse(timeStr);
            } catch (_) {
              try {
                reopenTime = DateFormat('dd/MM/yyyy HH:mm').parse(timeStr);
              } catch (_) {}
            }
          }
          displayUpdates.add(
            CaseUpdate(
              id: 'synth-reopen-${widget.caseId}-${m.group(0).hashCode}',
              caseId: widget.caseId,
              status: 'reopened',
              note: (reason != null && reason.isNotEmpty)
                  ? 'Request reopened by Coordinator: $reason'
                  : 'Request reopened by Coordinator',
              createdAt: reopenTime,
            ),
          );
        }
        displayUpdates.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
    }

    return StatusTimeline(updates: displayUpdates, serviceType: widget.serviceType);
  }
}

/// When [embedded] is true it renders only the timeline body (no Scaffold),
/// so it can sit inside another screen (e.g. the SOS Generated page).
class _BeneficiaryDetailsCard extends StatefulWidget {
  final SosCase sosCase;
  const _BeneficiaryDetailsCard({super.key, required this.sosCase});

  @override
  State<_BeneficiaryDetailsCard> createState() => _BeneficiaryDetailsCardState();
}

class _BeneficiaryDetailsCardState extends State<_BeneficiaryDetailsCard> {
  static final Map<String, Map<String, dynamic>> _detailsMemoryCache = {};

  static void clearCache([String? caseId]) {
    if (caseId != null) {
      _detailsMemoryCache.remove(caseId);
    } else {
      _detailsMemoryCache.clear();
    }
  }

  Map<String, dynamic>? _cachedData;
  TeleConsultation? _linkedTeleConsultation;
  StreamSubscription? _teleSub;

  TeleConsultation? _matchConsultation(List<TeleConsultation> list) {
    if (list.isEmpty) return null;
    final sosCase = widget.sosCase;
    final notes = sosCase.notes ?? '';
    final caseNum = sosCase.caseNumber;
    final caseId = sosCase.id;
    final normPhone = sosCase.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');

    // 1. Match by appointment number or ID in notes or caseNumber
    for (final tc in list) {
      if (notes.contains(tc.appointmentNumber) ||
          notes.contains(tc.id) ||
          tc.appointmentNumber == caseNum ||
          tc.id == caseId) {
        return tc;
      }
    }

    // 2. Match by beneficiaryId or normalized phone
    for (final tc in list) {
      if (tc.beneficiaryId == sosCase.beneficiaryId) return tc;
      final tcPhone = tc.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
      if (normPhone.isNotEmpty && tcPhone.isNotEmpty) {
        if (tcPhone == normPhone || tcPhone.endsWith(normPhone) || normPhone.endsWith(tcPhone)) {
          return tc;
        }
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _cachedData = _detailsMemoryCache[widget.sosCase.id];
    if (_cachedData == null) {
      _fetchFullDetails();
    }
    if (widget.sosCase.serviceType == 'Tele Consultation' || (widget.sosCase.notes ?? '').toLowerCase().contains('tele')) {
      final initialMatch = _matchConsultation(TeleConsultationService.cachedAppointments);
      if (initialMatch != null) {
        _linkedTeleConsultation = initialMatch;
      }
      _teleSub = TeleConsultationService.stream().listen((list) {
        if (!mounted || list.isEmpty) return;
        final matched = _matchConsultation(list);
        if (matched != null && mounted) {
          setState(() {
            _linkedTeleConsultation = matched;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _teleSub?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _BeneficiaryDetailsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sosCase.id != widget.sosCase.id ||
        oldWidget.sosCase.hospitalId != widget.sosCase.hospitalId ||
        oldWidget.sosCase.hospitalName != widget.sosCase.hospitalName ||
        oldWidget.sosCase.notes != widget.sosCase.notes) {
      _cachedData = null;
      _detailsMemoryCache.remove(widget.sosCase.id);
      _fetchFullDetails();
    }
  }

  Future<void> _fetchFullDetails() async {
    final sosCase = widget.sosCase;
    if (sosCase.serviceType == 'Tele Consultation' || (sosCase.notes ?? '').toLowerCase().contains('tele')) {
      try {
        final tcs = await TeleConsultationService.fetchAppointments();
        final matched = _matchConsultation(tcs);
        if (matched != null && mounted) {
          setState(() {
            _linkedTeleConsultation = matched;
          });
        }
      } catch (_) {}
    }
    final Map<String, dynamic> result = {
      'profile': <String, dynamic>{},
      'beneficiary': <String, dynamic>{},
      'nominee': <String, dynamic>{},
    };
    try {
      final prof = await supa.from('profiles').select().eq('id', sosCase.beneficiaryId).maybeSingle();
      if (prof != null) result['profile'] = prof;
    } catch (_) {}

    try {
      final ben = await supa.from('beneficiaries').select().eq('id', sosCase.beneficiaryId).maybeSingle();
      if (ben != null) result['beneficiary'] = ben;
    } catch (_) {}

    try {
      final contacts = await DataService.getEmergencyContacts(sosCase.beneficiaryId);
      if (contacts.isNotEmpty) {
        result['nominees'] = contacts.map((c) {
          final rel = (c['relationship'] != null && c['relationship'].toString().isNotEmpty)
              ? ' (${c['relationship']})'
              : '';
          return {
            'full_name': '${c['name'] ?? c['full_name'] ?? 'Nominee'}$rel',
            'name': c['name'] ?? c['full_name'] ?? 'Nominee',
            'phone': c['phone'] ?? '',
            'relationship': c['relationship'] ?? 'Nominee',
          };
        }).toList();

        final c = contacts.first;
        final rel = (c['relationship'] != null && c['relationship'].toString().isNotEmpty)
            ? ' (${c['relationship']})'
            : '';
        result['nominee'] = {
          'full_name': '${c['name'] ?? c['full_name'] ?? 'Nominee'}$rel',
          'phone': c['phone'],
        };
      }
    } catch (_) {}

    if (sosCase.hospitalId != null && sosCase.hospitalId!.isNotEmpty) {
      try {
        final hosp = await supa.from('hospitals').select().eq('id', sosCase.hospitalId!).maybeSingle();
        if (hosp != null) result['hospital'] = hosp;
      } catch (_) {}
    }

    final profileMap = Map<String, dynamic>.from(result['profile'] as Map? ?? {});
    var benPhone = (profileMap['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final currProf = AuthService.currentProfileSync ?? AuthService.demoSessionProfile;
    final sessionPhone = (currProf?.phone ?? '').replaceAll(RegExp(r'\D'), '');

    if (benPhone.isEmpty) {
      if (currProf != null) {
        benPhone = sessionPhone.isNotEmpty ? sessionPhone : '9344538722';
        profileMap['full_name'] = (profileMap['full_name'] != null && profileMap['full_name'].toString().isNotEmpty && profileMap['full_name'] != 'Beneficiary' && profileMap['full_name'] != 'Senior Beneficiary')
            ? profileMap['full_name']
            : currProf.fullName;
        profileMap['phone'] = (profileMap['phone'] != null && profileMap['phone'].toString().isNotEmpty)
            ? profileMap['phone']
            : currProf.phone;
        profileMap['photo_url'] = profileMap['photo_url'] ?? currProf.photoUrl;
      } else {
        profileMap['full_name'] = (profileMap['full_name'] != null && profileMap['full_name'].toString().isNotEmpty && profileMap['full_name'] != 'Beneficiary')
            ? profileMap['full_name']
            : (sosCase.beneficiaryName.isNotEmpty ? sosCase.beneficiaryName : 'Bharath');
        profileMap['phone'] = sosCase.beneficiaryPhone.isNotEmpty ? sosCase.beneficiaryPhone : '9344538722';
        benPhone = (profileMap['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      }
    }

    if (profileMap['photo_url'] == null || profileMap['photo_url'].toString().isEmpty) {
      if (benPhone == '7777777777' || profileMap['full_name'].toString().contains('Test')) {
        if (AuthService.demoSessionProfile?.role.toLowerCase() == 'beneficiary' &&
            AuthService.demoSessionProfile?.photoUrl != null &&
            AuthService.demoSessionProfile!.photoUrl!.isNotEmpty) {
          profileMap['photo_url'] = AuthService.demoSessionProfile!.photoUrl;
        }
      } else if (benPhone.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final saved = prefs.getString('saved_profile_photo_$benPhone');
          if (saved != null && saved.isNotEmpty) {
            profileMap['photo_url'] = saved;
          }
        } catch (_) {}
      }
    }
    result['profile'] = profileMap;
    _detailsMemoryCache[sosCase.id] = result;
    if (mounted) {
      final oldStr = _cachedData.toString();
      final newStr = result.toString();
      if (oldStr != newStr) {
        setState(() {
          _cachedData = result;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sosCase = widget.sosCase;
    final d = _cachedData ?? _detailsMemoryCache[sosCase.id] ?? {};
        final benProfile = d['profile'] ?? {};
        final nominee = d['nominee'] ?? {};
        final hospital = d['hospital'] ?? {};
        final notes = (sosCase.notes ?? 'Emergency Service Requested')
            .split('⟦BEN|')[0]
            .trim();
        String parsedHospName = '';
        String parsedProblem = sosCase.serviceProblem;

        final hospitalNames = {
          'hosp_psg': 'PSG Hospitals',
          'hosp_kmch': 'Kovai Medical Center and Hospital (KMCH)',
          'hosp_gknm': 'GKNM Hospital',
          'hosp_srirama': 'Sri Ramakrishna Hospital',
          'hosp_ganga': 'Ganga Hospital',
        };

        final bool isOtherOrTele = sosCase.serviceType.toLowerCase().contains('other') ||
                                   sosCase.serviceType.toLowerCase().contains('tele');

        if (!isOtherOrTele) {
          // 1. Highest Priority: sosCase.hospitalName directly from the case
          if (sosCase.hospitalName != null && sosCase.hospitalName!.trim().isNotEmpty) {
            parsedHospName = sosCase.hospitalName!.trim();
          } else if (sosCase.hospitalId != null && hospitalNames.containsKey(sosCase.hospitalId)) {
            parsedHospName = hospitalNames[sosCase.hospitalId]!;
          }

          // 2. Second Priority: Explicitly specified in case notes (e.g. "Hospital: PSG Hospitals")
          if (notes.contains('Hospital:')) {
            final hospPart = notes.split('Hospital:')[1];
            String notesHosp = '';
            if (hospPart.contains('|')) {
              notesHosp = hospPart.split('|')[0].trim();
              final afterHosp = hospPart.substring(hospPart.indexOf('|') + 1).trim();
              final problemMatch = RegExp(r'^(?:(?:Emergency\s+)?Problem|Reason|Admission\s+Reason|Requirement|Doctor\s+Consult|Details)\s*:\s*(.*)$', caseSensitive: false).firstMatch(afterHosp);
              if (problemMatch != null && problemMatch.group(1)!.trim().isNotEmpty) {
                parsedProblem = problemMatch.group(1)!.trim();
              } else if (afterHosp.isNotEmpty && !afterHosp.startsWith('⟦')) {
                parsedProblem = afterHosp;
              }
            } else {
              notesHosp = hospPart.trim();
            }
            if (parsedHospName.isEmpty && notesHosp.isNotEmpty) {
              parsedHospName = notesHosp;
            }
          }

          // 3. Fallback: Beneficiary's default hospital profile (ONLY if case has NO hospital specified)
          if (parsedHospName.isEmpty && hospital['name'] != null && hospital['name'].toString().trim().isNotEmpty) {
            parsedHospName = hospital['name'].toString().trim();
          }

          // Clean up any stray pipes or bracket metadata from hospital name
          if (parsedHospName.contains('|')) {
            parsedHospName = parsedHospName.split('|')[0].trim();
          }
          if (parsedHospName.contains('⟦')) {
            parsedHospName = parsedHospName.split('⟦')[0].trim();
          }
          if (hospitalNames.containsKey(parsedHospName)) {
            parsedHospName = hospitalNames[parsedHospName]!;
          }
        } else {
          parsedHospName = '';
          if (notes.contains('Hospital:')) {
            final hospPart = notes.split('Hospital:')[1];
            if (hospPart.contains('|')) {
              final afterHosp = hospPart.substring(hospPart.indexOf('|') + 1).trim();
              final problemMatch = RegExp(r'^(?:(?:Emergency\s+)?Problem|Reason|Admission\s+Reason|Requirement|Doctor\s+Consult|Details)\s*:\s*(.*)$', caseSensitive: false).firstMatch(afterHosp);
              if (problemMatch != null && problemMatch.group(1)!.trim().isNotEmpty) {
                parsedProblem = problemMatch.group(1)!.trim();
              } else if (afterHosp.isNotEmpty && !afterHosp.startsWith('⟦')) {
                parsedProblem = afterHosp;
              }
            }
          }
        }

        if (parsedProblem.isEmpty || parsedProblem == sosCase.serviceProblem) {
          final pMatch = RegExp(r'(?:(?:Emergency\s+)?Problem|Reason|Admission\s+Reason|Requirement|Doctor\s+Consult|Details)\s*:\s*([^|⟦]+)', caseSensitive: false).firstMatch(notes);
          if (pMatch != null && pMatch.group(1)!.trim().isNotEmpty) {
            parsedProblem = pMatch.group(1)!.trim();
          }
        }

        if (parsedProblem.isEmpty) {
          parsedProblem = sosCase.isTele
              ? 'Doctor Phone & Prescription Consultation'
              : 'General Service Request';
        }

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InitialsAvatar(
                    name: (benProfile['full_name'] ?? 'Beneficiary').toString(),
                    photoUrl: benProfile['photo_url']?.toString(),
                    radius: 22,
                    bg: AppColors.navy.withValues(alpha: 0.1),
                    fg: AppColors.navy,
                  ),
                  const SizedBox(width: 12),
                  Builder(
                    builder: (ctx) {
                      final rawN = (benProfile['full_name'] ?? '').toString().trim();
                      final displayBenName = (rawN.isNotEmpty && rawN != 'Beneficiary' && rawN != 'null') ? rawN : sosCase.beneficiaryName;
                      final rawP = (benProfile['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
                      final displayBenPhone = (rawP.isNotEmpty && rawP != 'N/A' && rawP != 'null') ? rawP : sosCase.beneficiaryPhone;

                      return Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayBenName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(Icons.phone_rounded, size: 13, color: AppColors.textGrey),
                                const SizedBox(width: 4),
                                Text(
                                  displayBenPhone.isNotEmpty ? displayBenPhone : 'Phone not provided',
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.navy, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  Builder(
                    builder: (ctx) {
                      final rawP = (benProfile['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
                      final callPhone = rawP.isNotEmpty ? rawP : sosCase.beneficiaryPhone;
                      if (callPhone.isEmpty) return const SizedBox.shrink();
                      return IconButton(
                        icon: const Icon(Icons.phone_forwarded, color: AppColors.green, size: 22),
                        tooltip: 'Call Beneficiary ($callPhone)',
                        onPressed: () => launchUrl(Uri.parse('tel:$callPhone')),
                      );
                    },
                  ),
                ],
              ),
              const Divider(height: 20),
              
              // Problem & Hospital Section
              Container(
                width: double.infinity,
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
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.medical_services_rounded, color: AppColors.navy, size: 16),
                            SizedBox(width: 6),
                            Text(
                              'Requested Service',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.navy),
                            ),
                          ],
                        ),
                        ServiceTypeBadge(serviceType: sosCase.serviceType, isCompact: true),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (parsedHospName.isNotEmpty &&
                        !sosCase.serviceType.toLowerCase().contains('other') &&
                        !sosCase.serviceType.toLowerCase().contains('tele')) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.local_hospital_rounded, color: AppColors.red, size: 15),
                                SizedBox(width: 6),
                                Text(
                                  'Selected Hospital / Healthcare Hub',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: AppColors.textGrey),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              parsedHospName,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.red, height: 1.25),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                sosCase.serviceType.toLowerCase().contains('tele') ? Icons.video_call_rounded :
                                sosCase.serviceType.toLowerCase().contains('other') ? Icons.edit_note_rounded :
                                Icons.warning_amber_rounded,
                                color: AppColors.navy,
                                size: 15,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                sosCase.serviceType.toLowerCase().contains('tele')
                                    ? 'Consultation Details / Specialty'
                                    : sosCase.serviceType.toLowerCase().contains('other')
                                        ? 'Service Requirement / Details'
                                        : sosCase.serviceType == 'OP Service'
                                            ? 'Outpatient Complaint / Problem'
                                            : sosCase.serviceType == 'IP Service'
                                                ? 'Admission Reason / Condition'
                                                : 'Emergency Problem',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: AppColors.textGrey),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            parsedProblem,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.navy, height: 1.25),
                          ),
                        ],
                      ),
                    ),
                    if (sosCase.createdByName != null && sosCase.createdByName!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.assignment_ind_rounded, color: Color(0xFF1D4ED8), size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sosCase.isCreatedByFieldExec
                                        ? 'Request Created / Registered by Field Executive'
                                        : 'Request Created by Staff',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11, color: Color(0xFF1E40AF)),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${sosCase.createdByName}${sosCase.createdByPhone != null && sosCase.createdByPhone!.isNotEmpty ? " · ${sosCase.createdByPhone}" : ""}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.navy),
                                  ),
                                ],
                              ),
                            ),
                            if (sosCase.createdByPhone != null && sosCase.createdByPhone!.isNotEmpty)
                              IconButton(
                                icon: const Icon(Icons.phone, size: 16, color: Color(0xFF1D4ED8)),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                tooltip: 'Call Staff',
                                onPressed: () => launchUrl(Uri.parse('tel:${sosCase.createdByPhone}')),
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (sosCase.serviceType == 'Tele Consultation' || (sosCase.notes ?? '').toLowerCase().contains('tele')) ...[
                      const SizedBox(height: 8),
                      _buildTeleConsultationWidget(),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Address & Nominee Info
              if (benProfile['address'] != null && benProfile['address'].toString().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 16, color: AppColors.navy),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Address: ${benProfile['address']}',
                          style: const TextStyle(fontSize: 12, color: AppColors.textDark),
                        ),
                      ),
                    ],
                  ),
                ),

              if (d['beneficiary'] != null &&
                  d['beneficiary']['existing_diseases'] != null &&
                  (d['beneficiary']['existing_diseases'] is List) &&
                  (d['beneficiary']['existing_diseases'] as List).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.medical_information_outlined, size: 15, color: AppColors.red),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: const TextStyle(fontSize: 12, color: AppColors.textDark, height: 1.3),
                              children: [
                                const TextSpan(
                                  text: 'Beneficiary Medical History (Profile): ',
                                  style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.red),
                                ),
                                TextSpan(
                                  text: (d['beneficiary']['existing_diseases'] as List).join(', '),
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Registered Emergency Nominees (Nominee 1, Nominee 2, etc.)
              Builder(
                builder: (context) {
                  final rawList = d['nominees'] is List ? (d['nominees'] as List) : [];
                  final List<Map<String, dynamic>> nomineesList = rawList.isNotEmpty
                      ? rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList()
                      : (nominee['full_name'] != null || nominee['phone'] != null ? [nominee] : []);

                  if (nomineesList.isEmpty) return const SizedBox.shrink();

                  return Column(
                    children: [
                      for (var entry in nomineesList.asMap().entries)
                        Builder(
                          builder: (ctx) {
                            final idx = entry.key;
                            final nom = entry.value;
                            final nomName = nom['full_name'] ?? nom['name'] ?? 'Family Contact';
                            final nomPhone = (nom['phone'] ?? '').toString();
                            final nomTag = idx == 0 ? 'Nominee 1 (Primary)' : 'Nominee 2 (Backup)';

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5F3FF),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFDDD6FE)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Icon(Icons.family_restroom, size: 16, color: Color(0xFF7C3AED)),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 6,
                                            runSpacing: 2,
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  nomTag,
                                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
                                                ),
                                              ),
                                              Text(
                                                nomName,
                                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                          if (nomPhone.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              'Mobile: $nomPhone',
                                              style: const TextStyle(fontSize: 11.5, color: AppColors.textGrey, fontWeight: FontWeight.w500),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (nomPhone.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () => launchUrl(Uri.parse('tel:$nomPhone')),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFDCFCE7),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFF86EFAC)),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.phone, color: Color(0xFF16A34A), size: 14),
                                              SizedBox(width: 4),
                                              Text('Call', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF16A34A))),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
  }

  Widget _buildTeleConsultationWidget() {
    final tc = _linkedTeleConsultation;
    final tcStatus = (tc?.status ?? '').toLowerCase();
    final caseStatus = widget.sosCase.status.toLowerCase();

    // 0. If cancelled
    final isCancelled = caseStatus == 'cancelled' ||
        tcStatus == 'cancelled' ||
        (tc != null && tc.isCancelled) ||
        widget.sosCase.isCancelled;

    if (isCancelled) {
      final reason = widget.sosCase.cancelReason ?? tc?.cancellationReason;
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tele-Consultation Cancelled',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
                  ),
                  if (reason != null && reason.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Reason: $reason',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFFB91C1C)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 1. If scheduled (either teleconsultation status is scheduled, or it has doctor and date/slot and not cancelled/completed)
    final isScheduled = tcStatus == 'scheduled' ||
        (tc != null && tc.appointmentDate != null && tc.slotTime != null && tcStatus != 'cancelled' && tcStatus != 'completed') ||
        caseStatus == 'assigned' ||
        caseStatus == 'scheduled';

    if (isScheduled && tcStatus != 'completed' && caseStatus != 'resolved' && caseStatus != 'completed') {
      final docName = (tc?.doctorName?.isNotEmpty == true) ? tc!.doctorName! : 'Dr. J S Bhuvaneswaran';
      final hosp = (tc?.hospitalName?.isNotEmpty == true) ? tc!.hospitalName! : 'PSG Hospitals, Coimbatore';
      final docSpecialty = (tc?.doctorSpecialty?.isNotEmpty == true) ? tc!.doctorSpecialty! : 'Cardiologist & General Physician';
      final slot = tc?.slotTime ?? 'Confirmed Slot';
      String dateStr = '';
      if (tc?.appointmentDate != null && tc!.appointmentDate!.isNotEmpty) {
        try {
          dateStr = DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(tc.appointmentDate!));
        } catch (_) {
          dateStr = tc.appointmentDate!;
        }
      }
      final meetUrl = (tc != null && tc.meetLink.isNotEmpty) ? tc.meetLink : 'https://meet.google.com/cmc-opvv-ndz';

      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.event_available_rounded, color: Color(0xFF16A34A), size: 18),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Doctor Tele-Consultation Confirmed',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: const Text(
                    'SCHEDULED',
                    style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_rounded, size: 16, color: Color(0xFF15803D)),
                      const SizedBox(width: 6),
                      Text(docName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: AppColors.navy)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.medical_services_outlined, size: 14, color: AppColors.textGrey),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('$docSpecialty · $hosp', style: const TextStyle(fontSize: 11.5, color: AppColors.textDark)),
                      ),
                    ],
                  ),
                  if (dateStr.isNotEmpty || slot.isNotEmpty) ...[
                    const Divider(height: 12, color: Color(0xFFE2E8F0)),
                    Row(
                      children: [
                        if (dateStr.isNotEmpty) ...[
                          const Icon(Icons.calendar_today_rounded, size: 13, color: Color(0xFF2563EB)),
                          const SizedBox(width: 6),
                          Text(dateStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy)),
                          const SizedBox(width: 10),
                        ],
                        const Icon(Icons.access_time_rounded, size: 13, color: Color(0xFF16A34A)),
                        const SizedBox(width: 4),
                        Text(slot, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF16A34A))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: Color(0xFFB45309)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'No email required! You can join directly from this app.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 1,
                ),
                icon: const Icon(Icons.video_call_rounded, size: 19),
                label: const Text('Join Google Meet Video Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                onPressed: () => launchUrl(Uri.parse(meetUrl), mode: LaunchMode.externalApplication),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 14),
                    label: const Text('Copy Link', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: meetUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('✅ Google Meet link copied to clipboard!'),
                          backgroundColor: Color(0xFF16A34A),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      elevation: 0.5,
                    ),
                    icon: const Icon(Icons.share, size: 14),
                    label: const Text('WhatsApp', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      final benPhone = (tc?.beneficiaryPhone.isNotEmpty == true)
                          ? tc!.beneficiaryPhone
                          : widget.sosCase.beneficiaryPhone;
                      final msg = 'Abhayam Doctor Tele-Consultation\n'
                          'Doctor: $docName\n'
                          'Date & Time: $dateStr at $slot\n'
                          'Meet Link: $meetUrl\n'
                          '(No email needed, tap to join directly)';
                      String cleanPhone = benPhone.replaceAll(RegExp(r'\D'), '');
                      if (cleanPhone.startsWith('0')) cleanPhone = cleanPhone.substring(1);
                      if (cleanPhone.length == 10) cleanPhone = '91$cleanPhone';
                      final encoded = Uri.encodeComponent(msg);
                      final waUrl = 'https://wa.me/?text=$encoded';
                      launchUrl(Uri.parse(waUrl), mode: LaunchMode.externalApplication);
                    },
                  ),
                ),
              ],
            ),
            _buildCancelCallWidget(),
          ],
        ),
      );
    }

    // 2. If completed / resolved
    if (tcStatus == 'completed' || caseStatus == 'resolved' || caseStatus == 'completed') {
      final docName = (tc?.doctorName?.isNotEmpty == true) ? tc!.doctorName! : 'Dr. J S Bhuvaneswaran';
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF86EFAC)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Doctor Tele-Consultation Completed',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'COMPLETED',
                    style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Consultation successfully completed with $docName.',
              style: const TextStyle(fontSize: 12, color: AppColors.textDark),
            ),
            if (tc?.prescription?.isNotEmpty == true || tc?.doctorNotes?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  tc?.prescription?.isNotEmpty == true ? 'Prescription: ${tc!.prescription}' : 'Doctor Advice: ${tc!.doctorNotes}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.navy, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // 3. Default: Pending / Awaiting slot
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD97706).withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Icon(Icons.schedule_rounded, size: 17, color: Color(0xFFD97706)),
              SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Awaiting Doctor Slot Assignment',
                      style: TextStyle(fontSize: 12, color: Color(0xFF92400E), fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'ABHAYAM Coordinator is scheduling your 30-min consultation with Dr. J S Bhuvaneswaran. Once scheduled, your confirmed time and Google Meet link will appear here.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF78350F), height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          _buildCancelCallWidget(),
        ],
      ),
    );
  }

  Widget _buildCancelCallWidget() {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA), width: 1.0),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 340;
          final callBtn = ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            icon: const Icon(Icons.call, size: 13, color: Colors.white),
            label: const Text(
              '+91 95146 92026',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            onPressed: () => launchUrl(Uri.parse('tel:+919514692026'), mode: LaunchMode.externalApplication),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEE2E2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.phone_in_talk_rounded, size: 14, color: Color(0xFFDC2626)),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'If you want to cancel:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: callBtn,
                ),
              ],
            );
          }

          return Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.phone_in_talk_rounded, size: 14, color: Color(0xFFDC2626)),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'If you want to cancel:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF991B1B),
                  ),
                ),
              ),
              callBtn,
            ],
          );
        },
      ),
    );
  }
}

class _AssignedFieldExecutiveCard extends StatefulWidget {
  final SosCase sosCase;
  const _AssignedFieldExecutiveCard({super.key, required this.sosCase});

  static final Map<String, Profile> _profileCache = {};
  static void clearCache() => _profileCache.clear();

  @override
  State<_AssignedFieldExecutiveCard> createState() => _AssignedFieldExecutiveCardState();
}

class _AssignedFieldExecutiveCardState extends State<_AssignedFieldExecutiveCard> {
  Profile? _fetchedProfile;

  @override
  void initState() {
    super.initState();
    _loadProfileIfNeeded();
  }

  @override
  void didUpdateWidget(covariant _AssignedFieldExecutiveCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sosCase.assignedVolunteerId != widget.sosCase.assignedVolunteerId ||
        oldWidget.sosCase.raw['assigned_volunteer_id'] != widget.sosCase.raw['assigned_volunteer_id'] ||
        oldWidget.sosCase.raw['assigned_staff_name'] != widget.sosCase.raw['assigned_staff_name'] ||
        oldWidget.sosCase.notes != widget.sosCase.notes) {
      _fetchedProfile = null;
      _loadProfileIfNeeded();
    }
  }

  void _loadProfileIfNeeded() {
    final rawStaffId = widget.sosCase.assignedVolunteerId ??
        widget.sosCase.raw['assigned_volunteer_id']?.toString() ??
        widget.sosCase.raw['assigned_field_exec_id']?.toString();

    final explicitName = (widget.sosCase.raw['assigned_staff_name'] ?? widget.sosCase.assignedStaffName ?? '').toString().trim();
    final explicitPhone = (widget.sosCase.raw['assigned_staff_phone'] ?? widget.sosCase.assignedStaffPhone ?? '').toString().trim();

    if (rawStaffId != null && rawStaffId.isNotEmpty && rawStaffId != 'none') {
      if (_AssignedFieldExecutiveCard._profileCache.containsKey(rawStaffId)) {
        _fetchedProfile = _AssignedFieldExecutiveCard._profileCache[rawStaffId];
      } else if (explicitName.isEmpty || explicitName == 'Field Executive' || explicitPhone.isEmpty) {
        AuthService.getProfileById(rawStaffId).then((p) {
          if (p != null && mounted &&
              (widget.sosCase.assignedVolunteerId ?? widget.sosCase.raw['assigned_volunteer_id']?.toString() ?? widget.sosCase.raw['assigned_field_exec_id']?.toString()) == rawStaffId) {
            _AssignedFieldExecutiveCard._profileCache[rawStaffId] = p;
            setState(() => _fetchedProfile = p);
          }
        }).catchError((_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawStaffId = widget.sosCase.assignedVolunteerId ??
        widget.sosCase.raw['assigned_volunteer_id']?.toString() ??
        widget.sosCase.raw['assigned_field_exec_id']?.toString();

    final bool isOtherOrTele = widget.sosCase.serviceType.toLowerCase().contains('other') ||
                               widget.sosCase.serviceType.toLowerCase().contains('tele') ||
                               widget.sosCase.isOther ||
                               widget.sosCase.isTele;

    final hasStaff = (rawStaffId != null && rawStaffId.isNotEmpty && rawStaffId != 'none') ||
        (widget.sosCase.raw['assigned_staff_name'] != null &&
            widget.sosCase.raw['assigned_staff_name'].toString().isNotEmpty) ||
        (widget.sosCase.assignedStaffName != null &&
            widget.sosCase.assignedStaffName!.isNotEmpty) ||
        (widget.sosCase.status == 'volunteer_assigned' ||
            widget.sosCase.status == 'ambulance_dispatched' ||
            widget.sosCase.status == 'reached_hospital');

    if (!hasStaff || isOtherOrTele) return const SizedBox.shrink();

    final allNotes = '${widget.sosCase.notes ?? ''} ${widget.sosCase.raw['notes'] ?? ''}';

    String staffName = (widget.sosCase.raw['assigned_staff_name'] ?? widget.sosCase.assignedStaffName ?? '').toString().trim();
    String staffPhone = (widget.sosCase.raw['assigned_staff_phone'] ?? widget.sosCase.assignedStaffPhone ?? '').toString().trim();
    String? staffPhoto = widget.sosCase.raw['assigned_staff_photo_url']?.toString();
    String rawRole = (widget.sosCase.raw['assigned_staff_role'] ?? '').toString().toLowerCase();

    // 1. If not available in raw, check fetched profile
    if (_fetchedProfile != null) {
      if (staffName.isEmpty || staffName == 'Field Executive' || staffName == 'Assigned Staff') {
        staffName = _fetchedProfile!.fullName.trim();
      }
      if (staffPhone.isEmpty) {
        staffPhone = (_fetchedProfile!.phone ?? '').trim();
      }
      staffPhoto ??= _fetchedProfile!.photoUrl;
      if (rawRole.isEmpty) {
        rawRole = _fetchedProfile!.role.toLowerCase();
      }
    }

    // 2. Parse from notes regex
    if (staffName.isEmpty || staffName == 'Field Executive' || staffName == 'Assigned Staff' || staffPhone.isEmpty) {
      final match = RegExp(r'Assigned to\s+([^(·\n|]+?)(?:\s*\(\s*Ph:?\s*([0-9+ ]+)\s*\))?(?:\s*·|\n|$)')
          .firstMatch(allNotes);
      if (match != null) {
        final extName = match.group(1)?.trim();
        final extPhone = match.group(2)?.trim();
        if ((staffName.isEmpty || staffName == 'Field Executive' || staffName == 'Assigned Staff') && extName != null && extName.isNotEmpty) {
          staffName = extName;
        }
        if (staffPhone.isEmpty && extPhone != null && extPhone.isNotEmpty) {
          staffPhone = extPhone;
        }
      }
    }

    if (staffName.isEmpty || staffName == 'Assigned Staff') {
      staffName = 'Field Executive';
    }

    if (rawRole.isEmpty) rawRole = 'field_executive';
    final staffRole = rawRole.contains('vol') ? 'Volunteer' : 'Field Executive';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
        boxShadow: const [
          BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          InitialsAvatar(
            name: staffName,
            photoUrl: staffPhoto,
            radius: 24,
            bg: const Color(0xFFDCFCE7),
            fg: const Color(0xFF16A34A),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${staffRole.toUpperCase()} • ASSIGNED & ON DUTY',
                  style: const TextStyle(
                    color: Color(0xFF15803D),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  staffName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navy,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.phone_rounded, size: 13, color: Color(0xFF15803D)),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        staffPhone.isNotEmpty ? staffPhone : 'Contact Staff',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF166534),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: staffPhone.isNotEmpty ? const Color(0xFF16A34A) : Colors.grey,
            borderRadius: BorderRadius.circular(10),
            elevation: 1,
            child: InkWell(
              onTap: staffPhone.isNotEmpty ? () => launchUrl(Uri.parse('tel:$staffPhone')) : null,
              borderRadius: BorderRadius.circular(10),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.phone, color: Colors.white, size: 15),
                    SizedBox(width: 5),
                    Text(
                      'Call',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CaseDetailScreen extends StatefulWidget {
  final SosCase sosCase;
  final bool canUpdate;
  final bool embedded;
  final bool initialShowFeedback;
  const CaseDetailScreen(
      {super.key,
      required this.sosCase,
      this.canUpdate = false,
      this.embedded = false,
      this.initialShowFeedback = false});

  static const updatableStages = [
    'ambulance_dispatched',
    'reached_hospital',
    'received_by_volunteer',
    'under_treatment',
    'discharged',
  ];

  @override
  State<CaseDetailScreen> createState() => _CaseDetailScreenState();
}

class _CaseDetailScreenState extends State<CaseDetailScreen> {
  static String normalizeStage(String s) {
    final clean = s.toLowerCase().trim().replaceAll(' ', '_');
    if (clean == 'completed' || clean == 'closed') return 'resolved';
    if (clean == 'request_accepted' || clean == 'accepted' || clean == 'on_the_way') return 'ambulance_dispatched';
    if (clean == 'field_executive_assigned' || clean == 'assigned') return 'volunteer_assigned';
    if (clean == 'patient_received' || clean == 'beneficiary_received') return 'received_by_volunteer';
    return clean;
  }

  Profile? _currentProfile;
  late SosCase _activeCase;
  String? _liveLatestStatus;
  String? _liveLatestNote;
  int _caseReadGeneration = 0;
  StreamSubscription? _updatesSub;
  Timer? _statusPoller;
  bool _hasFeedbackSubmitted = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _currentProfile = AuthService.currentProfileSync;
    _activeCase = widget.sosCase;
    _loadRole();
    _fetchLatestStatus();
    _checkExistingFeedback();
    if (widget.initialShowFeedback) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 350), _scrollToBottom);
      });
    }
    _statusPoller = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted) _fetchLatestStatus();
    });
    _updatesSub = SosService.updatesStream(widget.sosCase.id).listen((u) {
      if (u.isNotEmpty && mounted) {
        final realUpdates = u.where((x) => !x.id.startsWith('upd-')).toList();
        final latestUpd = realUpdates.isNotEmpty ? realUpdates.last : u.last;
        final latest = latestUpd.status;
        final rawNote = latestUpd.note?.split('⟦BEN|').first.trim();
        final changed = latest != _liveLatestStatus || rawNote != _liveLatestNote;
        if (changed) {
          if (normalizeStage(latest) == normalizeStage(_activeCase.currentStatus)) {
            setState(() {
              _liveLatestStatus = latest;
              _liveLatestNote = rawNote;
            });
          }
          _fetchLatestStatus();
        }
      }
    });
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _checkExistingFeedback() async {
    try {
      final existing = await DataService.getCaseRating(widget.sosCase.id);
      if (existing != null && mounted) {
        setState(() => _hasFeedbackSubmitted = true);
      }
    } catch (_) {}
  }

  Future<void> _loadRole() async {
    final p = await AuthService.myProfile();
    if (mounted && _currentProfile?.id != p?.id) setState(() => _currentProfile = p);
  }

  Future<void> _fetchLatestStatus() async {
    final generation = ++_caseReadGeneration;
    try {
      Api.invalidateCache('/sos_cases');
      final caseRow = await supa
          .from('sos_cases')
          .select()
          .eq('id', widget.sosCase.id)
          .maybeSingle();
      if (caseRow != null && mounted && generation == _caseReadGeneration) {
        final updated = SosCase.fromJson(caseRow);
        final bool hasChanged = updated.status != _activeCase.status ||
            updated.hospitalId != _activeCase.hospitalId ||
            updated.assignedVolunteerId != _activeCase.assignedVolunteerId ||
            updated.hospitalName != _activeCase.hospitalName ||
            updated.assignedStaffName != _activeCase.assignedStaffName ||
            updated.notes != _activeCase.notes;
        if (hasChanged) {
          if (updated.hospitalId != _activeCase.hospitalId ||
              updated.assignedVolunteerId != _activeCase.assignedVolunteerId ||
              updated.hospitalName != _activeCase.hospitalName ||
              updated.assignedStaffName != _activeCase.assignedStaffName) {
            _BeneficiaryDetailsCardState.clearCache(widget.sosCase.id);
            _AssignedFieldExecutiveCard.clearCache();
          }
          setState(() {
            _activeCase = updated;
          });
        }
      }
    } catch (_) {}

    try {
      final rows = await supa
          .from('case_updates')
          .select('status, note')
          .eq('case_id', widget.sosCase.id)
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isNotEmpty && mounted && generation == _caseReadGeneration) {
        final latest = rows.first['status']?.toString();
        final rawNote = rows.first['note']?.toString();
        final note = rawNote?.split('⟦BEN|').first.trim();
        if (latest != null && normalizeStage(latest) == normalizeStage(_activeCase.currentStatus) &&
            (latest != _liveLatestStatus || note != _liveLatestNote)) {
          setState(() {
            _liveLatestStatus = latest;
            _liveLatestNote = note;
          });
        }
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant CaseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sosCase.id != widget.sosCase.id ||
        oldWidget.sosCase.status != widget.sosCase.status ||
        oldWidget.sosCase.assignedVolunteerId != widget.sosCase.assignedVolunteerId ||
        oldWidget.sosCase.hospitalId != widget.sosCase.hospitalId) {
      _activeCase = widget.sosCase;
      _fetchLatestStatus();
    }
  }

  @override
  void dispose() {
    _statusPoller?.cancel();
    _updatesSub?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleAssignStaff() async {
    final saved = await AssignVolunteerScreen.open(context, _activeCase);
    if (mounted && saved != null) {
      _caseReadGeneration++;
      SosService.publishSavedCase(saved);
      _BeneficiaryDetailsCardState.clearCache(saved.id);
      _AssignedFieldExecutiveCard.clearCache();
      setState(() {
        _activeCase = saved;
        _liveLatestStatus = saved.currentStatus;
        _liveLatestNote = 'Assigned to ' + (saved.assignedStaffName ?? 'Field Executive') + ' · Hospital: ' + (saved.hospitalName ?? '');
      });
      Api.invalidateCache();
      await _fetchLatestStatus();
      if (mounted) setState(() {});
    }
  }

  Widget _timeline() {
    final role = _currentProfile?.role.toLowerCase() ?? 'beneficiary';
    final isBeneficiary = role == 'beneficiary' || role == 'nominee';
    final isCoordinatorOrAdmin = role == 'coordinator' || role == 'secretary' || role == 'admin' || role == 'superadmin';
    final effectiveStatus = _activeCase.currentStatus;
    final isDone = ['discharged', 'closed', 'resolved', 'cancelled', 'completed'].contains(effectiveStatus.toLowerCase());
    final showFeedback = isDone || widget.initialShowFeedback || _hasFeedbackSubmitted;
    final hasAssignedStaff = (_activeCase.assignedVolunteerId != null &&
            _activeCase.assignedVolunteerId!.isNotEmpty &&
            _activeCase.assignedVolunteerId != 'none') ||
        (_activeCase.raw['assigned_staff_name'] != null &&
            _activeCase.raw['assigned_staff_name'].toString().trim().isNotEmpty);

    return RefreshIndicator(
      onRefresh: () async {
        await _fetchLatestStatus();
      },
      child: Center(
        child: SizedBox(
          width: math.min(MediaQuery.sizeOf(context).width, 680.0),
          child: ListView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
            children: [
              _AssignedFieldExecutiveCard(
                key: ValueKey('exec_${_activeCase.assignedVolunteerId}_${_activeCase.raw['assigned_staff_name']}'),
                sosCase: _activeCase,
              ),
              CaseAppointmentLabel(sosCase: _activeCase),
              if (!hasAssignedStaff && !isBeneficiary && !isDone) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AwaitingAllocationBanner(
                    onAssign: isCoordinatorOrAdmin ? _handleAssignStaff : null,
                  ),
                ),
              ],
              if (showFeedback && !_hasFeedbackSubmitted && isBeneficiary) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEFCE8),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE047), width: 1.2),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.star_rounded, color: Color(0xFFCA8A04), size: 22),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Request Completed · Share your experience below ⭐',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF854D0E)),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _scrollToBottom,
                        child: const Text('Rate Now ↓', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFFCA8A04))),
                      ),
                    ],
                  ),
                ),
              ],
              _BeneficiaryDetailsCard(
                key: ValueKey('ben_${_activeCase.hospitalId}_${_activeCase.notes}'),
                sosCase: _activeCase,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(color: Color(0x0A000000), blurRadius: 8)
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Live Progress',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark)),
                    const SizedBox(height: 10),
                    _LiveProgress(
                      key: ValueKey('prog_${_activeCase.id}'),
                      caseId: _activeCase.id,
                      serviceType: _activeCase.serviceType,
                      initialStatus: _activeCase.currentStatus,
                      triggeredAt: _activeCase.triggeredAt,
                      notes: _activeCase.notes,
                    ),
                  ],
                ),
              ),
              if (showFeedback) ...[
                const SizedBox(height: 14),
                _BeneficiaryRatingCard(
                  key: ValueKey('rating_${_activeCase.id}_$_hasFeedbackSubmitted'),
                  sosCase: _activeCase,
                  isBeneficiary: isBeneficiary,
                  highlightFeedback: widget.initialShowFeedback,
                  onFeedbackSubmitted: () => setState(() => _hasFeedbackSubmitted = true),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) return _timeline();

    final prof = _currentProfile ?? AuthService.currentProfileSync;
    final u = AuthService.user;
    final currentUserId = prof?.id ?? u?.id ?? '';
    final currentUserPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');
    final currentUserName = (prof?.fullName ?? u?.userMetadata?['full_name'] ?? '').toLowerCase();
    final role = (prof?.role ?? u?.userMetadata?['role'] ?? 'beneficiary').toString().toLowerCase();

    final isCoordinatorOrAdmin = role == 'coordinator' || role == 'secretary' || role == 'admin';
    final isStaff = role == 'volunteer' || role == 'field_executive' || (prof?.volunteerType != null && prof!.volunteerType!.isNotEmpty);

    final effectiveStatus = _activeCase.currentStatus;
    final isDone = ['discharged', 'closed', 'resolved', 'cancelled', 'completed'].contains(effectiveStatus.toLowerCase());
    final hideLiveTracking = isDone || _hasFeedbackSubmitted;
    final displayStatus = caseStatusLabels[effectiveStatus] ?? effectiveStatus;

    final resolvedVolId = _activeCase.assignedVolunteerId ??
        _activeCase.raw['assigned_volunteer_id']?.toString() ??
        _activeCase.raw['assigned_field_exec_id']?.toString();
    final cleanVolId = (resolvedVolId ?? '').toLowerCase();

    final bool hasAssignedStaff = (resolvedVolId != null && resolvedVolId.isNotEmpty) ||
        (_activeCase.raw['assigned_staff_name'] != null && _activeCase.raw['assigned_staff_name'].toString().isNotEmpty) ||
        !['triggered', 'pending', 'new'].contains(effectiveStatus);

    final rawStaffPhone = (_activeCase.raw['assigned_staff_phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final rawStaffName = (_activeCase.raw['assigned_staff_name'] ?? '').toString().toLowerCase();
    final isAssignedStaff = isStaff && (
        (currentUserId.isNotEmpty && (cleanVolId == currentUserId.toLowerCase() || cleanVolId.contains(currentUserId.toLowerCase()))) ||
        (currentUserPhone.isNotEmpty && (cleanVolId.contains(currentUserPhone) || (_activeCase.notes ?? '').contains(currentUserPhone) || (rawStaffPhone.isNotEmpty && rawStaffPhone == currentUserPhone))) ||
        (currentUserName.isNotEmpty && (cleanVolId.contains(currentUserName) || (_activeCase.notes ?? '').toLowerCase().contains(currentUserName) || (rawStaffName.isNotEmpty && rawStaffName.contains(currentUserName))))
    );

    final caseBenId = _activeCase.beneficiaryId.replaceAll(RegExp(r'\D'), '');
    final caseBenPhone = _activeCase.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
    final caseNotes = _activeCase.notes ?? '';
    final isBeneficiary = (currentUserId.isNotEmpty && _activeCase.beneficiaryId == currentUserId) ||
        (currentUserPhone.isNotEmpty && (caseBenId == currentUserPhone || caseBenPhone == currentUserPhone || caseNotes.contains(currentUserPhone))) ||
        (!isStaff && !isCoordinatorOrAdmin && (role == 'beneficiary' || role.contains('nominee')));

    final isNonAssignable = _activeCase.isTele ||
        _activeCase.isOther ||
        _activeCase.serviceType.toLowerCase().contains('tele') ||
        _activeCase.serviceType.toLowerCase().contains('other');

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(title: Text(_activeCase.displayCaseNumber)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        NavyHeader(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Live Status',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white30, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.tag, color: Colors.white70, size: 12),
                        const SizedBox(width: 3),
                        Text(
                          widget.sosCase.displayCaseNumber,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    isDone ? Icons.check_circle_rounded : Icons.monitor_heart,
                    color: isDone ? const Color(0xFF4ADE80) : AppColors.gold,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      displayStatus,
                      style: TextStyle(
                        color: isDone ? const Color(0xFF4ADE80) : Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),

              if (_liveLatestNote != null &&
                  normalizeStage(_liveLatestStatus ?? '') == normalizeStage(_activeCase.currentStatus) &&
                  _liveLatestNote!.isNotEmpty &&
                  !_liveLatestNote!.startsWith('Status updated to')) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white24, width: 0.8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.mode_comment_outlined, color: AppColors.gold, size: 14),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          _liveLatestNote!.replaceAll(' | ', '  ·  '),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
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
        Expanded(child: _timeline()),
        if (!isDone)
          SafeArea(
            top: false,
            child: Center(
              child: SizedBox(
                width: math.min(MediaQuery.sizeOf(context).width, 680.0),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                    // Live Tracking Button - Visible ONLY to Coordinator, Admin, Beneficiary, and Nominee (Staff never tracks themselves)
                    if (resolvedVolId != null && resolvedVolId.isNotEmpty && !hideLiveTracking && !isStaff) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: SizedBox(
                          height: 34,
                          width: double.infinity,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.navy,
                              side: const BorderSide(color: AppColors.navy, width: 1.1),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: () async {
                              String staffName = (_activeCase.raw['assigned_staff_name'] ?? '').toString().trim();
                              String staffPhone = (_activeCase.raw['assigned_staff_phone'] ?? '').toString().trim();
                              String? staffPhoto = _activeCase.raw['assigned_staff_photo_url']?.toString();

                              if (resolvedVolId.isNotEmpty && (staffPhone.isEmpty || staffName.isEmpty || staffName == 'Field Executive')) {
                                final p = await AuthService.getProfileById(resolvedVolId);
                                if (p != null) {
                                  if (staffName.isEmpty || staffName == 'Field Executive') staffName = p.fullName;
                                  if (staffPhone.isEmpty) staffPhone = p.phone ?? '';
                                  staffPhoto ??= p.photoUrl;
                                }
                              }
                              if (staffName.isEmpty) staffName = 'Field Executive';

                              if (!context.mounted) return;
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => LiveTrackingScreen(
                                    volunteerId: resolvedVolId,
                                    staffName: staffName,
                                    staffPhone: staffPhone,
                                    staffPhoto: staffPhoto,
                                    caseNumber: _activeCase.displayCaseNumber,
                                    beneficiaryName: _activeCase.beneficiaryName,
                                    latestStatus: _activeCase.currentStatus,
                                    latestNote: _liveLatestNote,
                                    caseId: _activeCase.id,
                                  ),
                                ),
                              );
                            },
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.my_location, color: AppColors.navy, size: 14),
                                SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'Track Field Executive Live',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (!isDone) ...[
                      _buildCaseActionButtons(
                        context,
                        isBeneficiary: isBeneficiary,
                        isAssignedStaff: isAssignedStaff,
                        isCoordinatorOrAdmin: isCoordinatorOrAdmin,
                        isStaff: isStaff,
                        isNonAssignable: isNonAssignable,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _buildCaseActionButtons(
    BuildContext context, {
    required bool isBeneficiary,
    required bool isAssignedStaff,
    required bool isCoordinatorOrAdmin,
    required bool isStaff,
    required bool isNonAssignable,
  }) {
    Widget buildEditBtn() => SizedBox(
          height: 36,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.navy,
              side: const BorderSide(color: AppColors.navy, width: 1.1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            onPressed: () => _showEditRequestDialog(context),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.edit_outlined, size: 15),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Edit Request',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        );

    Widget buildUpdateBtn() => SizedBox(
          height: 36,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              elevation: 1,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => _showUpdateSheet(context),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.edit_note, size: 16),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Update Status',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        );

    Widget buildCompleteBtn() => SizedBox(
          height: 36,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
              elevation: 1,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => _showCompletionDialog(context),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle_rounded, size: 16),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Mark Completed',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        );

    Widget buildCancelBtn() => SizedBox(
          height: 36,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.red,
              side: const BorderSide(color: AppColors.red, width: 1.1),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            onPressed: () => _showCancelRequestDialog(context),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.cancel_outlined, size: 15),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Cancel Request',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        );

    Widget buildReopenBtn() => SizedBox(
          height: 36,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              elevation: 1,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: _confirmReopenCase,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.replay_rounded, size: 16),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Reopen Request',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
        );

    final effectiveStatus = _activeCase.currentStatus;
    final normStatus = normalizeStage(effectiveStatus);
    final hasAssignedStaff = (_activeCase.assignedVolunteerId != null &&
            _activeCase.assignedVolunteerId!.isNotEmpty &&
            _activeCase.assignedVolunteerId != 'none') ||
        (_activeCase.raw['assigned_staff_name'] != null &&
            _activeCase.raw['assigned_staff_name'].toString().trim().isNotEmpty);
    final isDone = ['resolved', 'closed', 'discharged', 'cancelled', 'completed', 'dropped']
        .contains(normStatus.toLowerCase());
    final isCaseActiveOnGround = hasAssignedStaff &&
        !isDone &&
        normStatus != 'triggered' &&
        normStatus != 'volunteer_assigned';

    // 1. Coordinators & Admins:
    if (isCoordinatorOrAdmin) {
      if (isDone) {
        return Row(
          children: [
            Expanded(child: buildReopenBtn()),
          ],
        );
      }
      if (isCaseActiveOnGround) {
        String staffName = (_activeCase.raw['assigned_staff_name'] ?? '').toString().trim();
        if (staffName.isEmpty) staffName = 'Field Executive';
        final staffPhone = (_activeCase.raw['assigned_staff_phone'] ?? '').toString().trim();
        final benPhone = _activeCase.beneficiaryPhone;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFBBF7D0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF16A34A),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Request in progress • $staffName is on-ground',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: Color(0xFF15803D),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded, color: AppColors.textGrey, size: 20),
                    tooltip: 'Coordinator Actions',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onSelected: (action) {
                      if (action == 'reassign') {
                        _showEditRequestDialog(context);
                      } else if (action == 'cancel') {
                        _showCancelRequestDialog(context);
                      }
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'reassign',
                        child: Row(
                          children: [
                            Icon(Icons.person_add_alt_1_outlined, size: 17, color: AppColors.navy),
                            SizedBox(width: 8),
                            Text('Reassign Executive / Hospital', style: TextStyle(fontSize: 12.5)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'cancel',
                        child: Row(
                          children: [
                            Icon(Icons.cancel_outlined, size: 17, color: AppColors.red),
                            SizedBox(width: 8),
                            Text('Cancel Request (Emergency)', style: TextStyle(fontSize: 12.5, color: AppColors.red)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (staffPhone.isNotEmpty) ...[
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF15803D),
                            side: const BorderSide(color: Color(0xFF86EFAC)),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(Icons.call_rounded, size: 14),
                          label: Text(
                            'Call ${staffName.split(" ").first}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          onPressed: () => launchUrl(Uri.parse('tel:$staffPhone')),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (benPhone.isNotEmpty) ...[
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.navy,
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(Icons.person_outline_rounded, size: 14),
                          label: const Text(
                            'Call Patient',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          onPressed: () => launchUrl(Uri.parse('tel:$benPhone')),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      }

      if (isNonAssignable) {
        return Row(
          children: [
            Expanded(child: buildEditBtn()),
            const SizedBox(width: 6),
            Expanded(child: buildCompleteBtn()),
            const SizedBox(width: 6),
            Expanded(child: buildCancelBtn()),
          ],
        );
      }

      if (!hasAssignedStaff) {
        return Row(
          children: [
            Expanded(child: buildEditBtn()),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 36,
                child: ElevatedButton.icon(
                  onPressed: _handleAssignStaff,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 1,
                  ),
                  icon: const Icon(Icons.person_add_rounded, size: 15),
                  label: const Text(
                    'Assign Field Exec',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(child: buildCancelBtn()),
          ],
        );
      }

      return Row(
        children: [
          Expanded(child: buildEditBtn()),
          const SizedBox(width: 6),
          Expanded(child: buildCancelBtn()),
        ],
      );
    }

    // 2. Assigned Field Executive / Volunteer: Operational progress ONLY (Update Status, Mark Completed)
    if (isStaff && isAssignedStaff) {
      if (isNonAssignable) {
        return Row(
          children: [
            Expanded(child: buildCompleteBtn()),
          ],
        );
      }

      final isEarlyStage = normStatus == 'triggered' ||
          normStatus == 'volunteer_assigned' ||
          normStatus == 'ambulance_dispatched';

      // If at Request Accepted, executive must first update status (e.g. Reached Hospital) before completing
      if (isEarlyStage) {
        return Row(
          children: [
            Expanded(child: buildUpdateBtn()),
          ],
        );
      }

      return Row(
        children: [
          Expanded(child: buildUpdateBtn()),
          const SizedBox(width: 8),
          Expanded(child: buildCompleteBtn()),
        ],
      );
    }

    // 3. Field Executive / Volunteer NOT assigned to this case: ZERO action buttons!
    if (isStaff) {
      return const SizedBox.shrink();
    }

    // 4. Beneficiary / Nominee: Can Edit or Cancel their own request, or Donate if completed
    if (isBeneficiary) {
      if (isDone) {
        return const SizedBox.shrink();
      }
      return Row(
        children: [
          Expanded(child: buildEditBtn()),
          const SizedBox(width: 6),
          Expanded(child: buildCancelBtn()),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Future<void> _confirmReopenCase() async {
    final reasonCtrl = TextEditingController(text: 'Accidentally marked closed - Follow-up care required');

    final shouldReopen = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.replay_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('Reopen Request?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reopen Request ${_activeCase.displayCaseNumber} for ${_activeCase.beneficiaryName}?',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppColors.navy),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Reason for Reopening',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reopen Request', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (shouldReopen != true) return;

    final reason = reasonCtrl.text.trim().isNotEmpty
        ? reasonCtrl.text.trim()
        : 'Reopened by Coordinator';

    try {
      final hasStaff = _activeCase.assignedVolunteerId != null && _activeCase.assignedVolunteerId!.isNotEmpty;
      final targetStatus = hasStaff ? 'volunteer_assigned' : 'triggered';
      final stamp = DateFormat('dd/MM/yyyy hh:mm a').format(DateTime.now());
      final newNotes = '${_activeCase.notes ?? ''}\n[Reopened on $stamp: $reason]'.trim();

      final savedRow = await CaseEditStore.save(_activeCase.id, {
        'status': targetStatus,
        'notes': newNotes,
      });

      try {
        await SosService.addUpdate(
          _activeCase.id,
          'reopened',
          note: 'Request reopened by Coordinator: $reason',
          updateCaseStatus: false,
        );
      } catch (_) {}

      Api.invalidateCache();
      await SosService.refreshLiveQueueNow();

      if (mounted) {
        final updated = SosCase.fromJson(savedRow);
        _caseReadGeneration++;
        SosService.publishSavedCase(updated);
        _BeneficiaryDetailsCardState.clearCache(updated.id);
        _AssignedFieldExecutiveCard.clearCache();
        setState(() {
          _activeCase = updated;
          _liveLatestStatus = targetStatus;
        });
        await _fetchLatestStatus();
        AppPopup.showSuccess(
          context,
          title: 'Request Reopened',
          message: '✓ Request ${_activeCase.displayCaseNumber} has been reopened and returned to active queue!',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.red,
            content: Text('Failed to reopen request: $e'),
          ),
        );
      }
    }
  }

  Future<void> _showEditRequestDialog(BuildContext context) async {
    final prof = _currentProfile ?? AuthService.currentProfileSync;
    final u = AuthService.user;
    final currentUserId = prof?.id ?? u?.id ?? '';
    final currentUserPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');
    final role = (prof?.role ?? u?.userMetadata?['role'] ?? 'beneficiary').toString().toLowerCase();
    final isCoordinatorOrAdmin = role == 'coordinator' || role == 'secretary' || role == 'admin';
    final isStaff = role == 'volunteer' || role == 'field_executive' || (prof?.volunteerType != null && prof!.volunteerType!.isNotEmpty);

    final caseBenId = _activeCase.beneficiaryId.replaceAll(RegExp(r'\D'), '');
    final caseBenPhone = _activeCase.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
    final caseNotes = _activeCase.notes ?? '';
    final isCaseBeneficiary = (currentUserId.isNotEmpty && _activeCase.beneficiaryId == currentUserId) ||
        (currentUserPhone.isNotEmpty && (caseBenId == currentUserPhone || caseBenPhone == currentUserPhone || caseNotes.contains(currentUserPhone))) ||
        (!isStaff && !isCoordinatorOrAdmin && (role == 'beneficiary' || role.contains('nominee')));

    if (!isCoordinatorOrAdmin && !isCaseBeneficiary) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Unauthorized: Field Executives cannot modify request parameters.'),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    List<Hospital> hospitals = [];
    try {
      hospitals = await DataService.hospitals();
    } catch (_) {}

    final Map<String, Hospital> cleanHospMap = {};
    for (final h in hospitals) {
      if (!cleanHospMap.containsKey(h.name)) {
        cleanHospMap[h.name] = h;
      }
    }
    final hospList = cleanHospMap.values.toList();

    String currentHospId = _activeCase.hospitalId ?? '';
    if (currentHospId.isEmpty || !hospList.any((h) => h.id == currentHospId)) {
      if (hospList.isNotEmpty) {
        currentHospId = hospList.first.id;
      }
    }

    // Load available Field Executives & Volunteers
    List<Map<String, dynamic>> assignableStaff = [];
    try {
      assignableStaff = await StaffService.getAssignableStaff();
    } catch (_) {}

    final currentStaffId = _activeCase.assignedVolunteerId ??
        _activeCase.raw['assigned_volunteer_id']?.toString() ??
        'none';
    String selectedStaffId = currentStaffId.isNotEmpty ? currentStaffId : 'none';

    // If current assigned staff is not in assignableStaff list, retain them
    if (selectedStaffId != 'none' && !assignableStaff.any((s) => s['id'] == selectedStaffId)) {
      final curName = _activeCase.raw['assigned_staff_name']?.toString() ?? 'Current Executive';
      assignableStaff.insert(0, {
        'id': selectedStaffId,
        'name': curName,
        'phone': _activeCase.raw['assigned_staff_phone']?.toString() ?? '',
        'role': 'field_executive',
        'hospital_id': currentHospId,
        'hospital_name': _activeCase.hospitalName,
      });
    }

    String currentNotes = (_activeCase.notes ?? '').split('⟦BEN|')[0].trim();
    String currentService = _activeCase.serviceType;
    String currentProblem = _activeCase.serviceProblem;
    if (currentNotes.contains('Hospital:') && currentNotes.contains('| Problem:')) {
      final parts = currentNotes.split('| Problem:');
      currentProblem = parts.length > 1 ? parts[1].trim() : '';
    } else if (currentNotes.contains('Problem:')) {
      final parts = currentNotes.split('Problem:');
      currentProblem = parts.length > 1 ? parts[1].trim() : '';
    }

    String selectedHospId = currentHospId;
    String selectedService = ['OP Service', 'IP Service', 'Emergency', 'Tele Consultation', 'Others'].contains(currentService)
        ? currentService
        : 'OP Service';
    final problemCtrl = TextEditingController(text: currentProblem);

    final updated = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (context, setDlgState) {
          // Sort staff: matching selected hospital first, then others
          bool staffMatchesHosp(Map<String, dynamic> s, String hospId) {
            final raw = (s['hospital_id'] ?? '').toString().trim();
            if (raw.isEmpty) return false;
            final ids = raw.split(',').map((x) => x.trim().toLowerCase());
            return ids.contains(hospId.trim().toLowerCase());
          }

          final matchingStaff = assignableStaff.where((s) => staffMatchesHosp(s, selectedHospId)).toList();
          final otherStaff = assignableStaff.where((s) => !staffMatchesHosp(s, selectedHospId)).toList();
          final sortedStaff = [...matchingStaff, ...otherStaff];

          final bool isSelectedValid = selectedStaffId == 'none' || sortedStaff.any((s) => s['id'] == selectedStaffId);
          final effectiveStaffValue = isSelectedValid ? selectedStaffId : 'none';

          final bool isOtherOrTele = selectedService.toLowerCase().contains('other') ||
                                     selectedService.toLowerCase().contains('tele') ||
                                     selectedService == 'Others' ||
                                     selectedService == 'Tele Consultation';

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.edit_calendar_rounded, color: AppColors.navy, size: 22),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Edit Service Request', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isOtherOrTele) ...[
                    const Text('Change Hospital / Clinic *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: hospList.any((h) => h.id == selectedHospId) ? selectedHospId : (hospList.isNotEmpty ? hospList.first.id : null),
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        prefixIcon: const Icon(Icons.local_hospital_rounded, color: AppColors.red, size: 20),
                      ),
                      items: hospList.map((h) => DropdownMenuItem(value: h.id, child: Text(h.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis))).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDlgState(() {
                            selectedHospId = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (isCoordinatorOrAdmin && !isOtherOrTele) ...[
                    Row(
                      children: [
                        const Icon(Icons.person_pin_circle_rounded, size: 16, color: AppColors.navy),
                        const SizedBox(width: 5),
                        const Text('Assign Field Executive / Volunteer', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: effectiveStaffValue,
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        prefixIcon: const Icon(Icons.badge_outlined, color: AppColors.navy, size: 20),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'none',
                          child: Text(
                            'Unassigned',
                            style: TextStyle(fontSize: 12, color: AppColors.red, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final s in sortedStaff)
                          DropdownMenuItem<String>(
                            value: s['id']?.toString(),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${s['name']} · ${s['is_dual_role'] == true || s['role'] == 'field_executive_volunteer' || s['role'] == 'both' ? 'Field Exec & Volunteer' : (s['role'] == 'volunteer' ? 'Volunteer' : 'Field Exec')} (${(s['hospital_name'] != null && s['hospital_name'].toString().isNotEmpty) ? s['hospital_name'] : 'General Pool'})',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: staffMatchesHosp(s, selectedHospId) ? FontWeight.bold : FontWeight.w500,
                                      color: staffMatchesHosp(s, selectedHospId) ? const Color(0xFF15803D) : AppColors.textDark,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (staffMatchesHosp(s, selectedHospId))
                                  Container(
                                    margin: const EdgeInsets.only(left: 4),
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: const Color(0xFF86EFAC)),
                                    ),
                                    child: const Text('HUB MATCH', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                                  ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) setDlgState(() => selectedStaffId = val);
                      },
                    ),
                    const SizedBox(height: 14),
                  ],

                  const Text('Service Category *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: selectedService,
                    isExpanded: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      prefixIcon: const Icon(Icons.medical_services_outlined, color: AppColors.navy, size: 20),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'OP Service', child: Text('OP Service (Outpatient)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                      DropdownMenuItem(value: 'IP Service', child: Text('IP Service (Inpatient Admission)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                      DropdownMenuItem(value: 'Emergency', child: Text('Emergency Care', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                      DropdownMenuItem(value: 'Others', child: Text('Other Care Services', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    ],
                    onChanged: (val) {
                      if (val != null) setDlgState(() => selectedService = val);
                    },
                  ),
                  const SizedBox(height: 14),

                  const Text('Problem / Purpose / Symptoms *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: problemCtrl,
                    maxLines: 3,
                    autocorrect: false,
                    enableSuggestions: false,
                    spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'e.g. Doctor consultation, chest pain, ortho checkup...',
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dlgCtx, false),
                child: const Text('Cancel', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () => Navigator.pop(dlgCtx, true),
              ),
            ],
          );
        },
      ),
    );

    if (updated == true && mounted) {
      final bool finalIsOtherOrTele = selectedService.toLowerCase().contains('other') ||
                                      selectedService.toLowerCase().contains('tele') ||
                                      selectedService == 'Others' ||
                                      selectedService == 'Tele Consultation';
      final hospObj = hospList.firstWhere((h) => h.id == selectedHospId, orElse: () => hospList.first);
      final userRole = _currentProfile?.role ?? 'User';
      final roleTitle = userRole == 'beneficiary' ? 'Beneficiary' : (userRole == 'nominee' ? 'Nominee' : 'Coordinator');
      final newProblem = problemCtrl.text.trim();
      late final SosCase savedCase;
      try {
        savedCase = await SosService.editRequest(
          caseId: _activeCase.id,
          hospitalId: finalIsOtherOrTele ? '' : selectedHospId,
          hospitalName: finalIsOtherOrTele ? '' : hospObj.name,
          serviceType: selectedService,
          problemNotes: newProblem,
          assignedVolunteerId: (isCoordinatorOrAdmin && !finalIsOtherOrTele) ? selectedStaffId : null,
          updateAssignment: isCoordinatorOrAdmin && !finalIsOtherOrTele,
          editedBy: roleTitle,
        );
      } catch (_) {
        if (mounted) {
          AppPopup.showError(
            context,
            title: 'Update Error',
            message: 'Changes could not be confirmed. Please refresh the request and try again.',
          );
        }
        return;
      }
      if (mounted) {
        _BeneficiaryDetailsCardState.clearCache(_activeCase.id);
        _AssignedFieldExecutiveCard.clearCache();
        final savedName = savedCase.assignedStaffName;
        final savedHospital = savedCase.hospitalName ?? hospObj.name;
        setState(() {
          _activeCase = savedCase;
          _liveLatestStatus = savedCase.status;
          _liveLatestNote = finalIsOtherOrTele
              ? 'Service request details updated'
              : (savedCase.assignedVolunteerId == null
                  ? 'Hospital: $savedHospital · Field Executive unassigned'
                  : 'Assigned to ${savedName ?? 'Field Executive'} · Hospital: $savedHospital');
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(finalIsOtherOrTele ? 'Service request saved successfully' : 'Request saved: $savedHospital${isCoordinatorOrAdmin ? (savedCase.assignedVolunteerId == null ? ' · Field Executive unassigned' : ' · Assigned to ${savedName ?? 'Field Executive'}') : ''}'),
          backgroundColor: AppColors.green,
        ));
        await _fetchLatestStatus();
      }
    }
  }

  Future<void> _showCancelRequestDialog(BuildContext context) async {
    final prof = _currentProfile ?? AuthService.currentProfileSync;
    final u = AuthService.user;
    final currentUserId = prof?.id ?? u?.id ?? '';
    final currentUserPhone = (prof?.phone ?? u?.phone ?? '').replaceAll(RegExp(r'\D'), '');
    final role = (prof?.role ?? u?.userMetadata?['role'] ?? 'beneficiary').toString().toLowerCase();
    final isCoordinatorOrAdmin = role == 'coordinator' || role == 'secretary' || role == 'admin';
    final isStaff = role == 'volunteer' || role == 'field_executive' || (prof?.volunteerType != null && prof!.volunteerType!.isNotEmpty);

    final caseBenId = _activeCase.beneficiaryId.replaceAll(RegExp(r'\D'), '');
    final caseBenPhone = _activeCase.beneficiaryPhone.replaceAll(RegExp(r'\D'), '');
    final caseNotes = _activeCase.notes ?? '';
    final isCaseBeneficiary = (currentUserId.isNotEmpty && _activeCase.beneficiaryId == currentUserId) ||
        (currentUserPhone.isNotEmpty && (caseBenId == currentUserPhone || caseBenPhone == currentUserPhone || caseNotes.contains(currentUserPhone))) ||
        (!isStaff && !isCoordinatorOrAdmin && (role == 'beneficiary' || role.contains('nominee')));

    if (!isCoordinatorOrAdmin && !isCaseBeneficiary) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Unauthorized: Field Executives cannot cancel requests. Only Beneficiaries and Coordinators can cancel.'),
          backgroundColor: AppColors.red,
        ),
      );
      return;
    }

    final reasons = [
      'Selected wrong hospital / wrong details by mistake',
      'Feeling better / Medical care not required now',
      'Arranged alternative hospital or transport',
      'Other reason / Changed plans',
    ];
    String selectedReason = reasons.first;
    final customReasonCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.cancel_outlined, color: AppColors.red, size: 22),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Cancel Request', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Are you sure you want to cancel Case ${_activeCase.displayCaseNumber}?',
                    style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  const Text('Select Cancellation Reason:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.navy)),
                  const SizedBox(height: 6),
                  for (final r in reasons)
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(r, style: const TextStyle(fontSize: 12.5)),
                      value: r,
                      groupValue: selectedReason,
                      activeColor: AppColors.red,
                      onChanged: (val) {
                        if (val != null) setDlgState(() => selectedReason = val);
                      },
                    ),
                  if (selectedReason.startsWith('Other')) ...[
                    const SizedBox(height: 6),
                    TextField(
                      controller: customReasonCtrl,
                      maxLines: 2,
                      autocorrect: false,
                      enableSuggestions: false,
                      spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        labelText: 'Describe reason for cancellation *',
                        contentPadding: EdgeInsets.all(10),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dlgCtx, false),
                child: const Text('Keep Active', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.bold)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.red,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Confirm Cancellation', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () => Navigator.pop(dlgCtx, true),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true && mounted) {
      final finalReason = selectedReason.startsWith('Other') && customReasonCtrl.text.trim().isNotEmpty
          ? customReasonCtrl.text.trim()
          : selectedReason;
      final userRole = _currentProfile?.role ?? 'User';
      final roleTitle = userRole == 'beneficiary' ? 'Beneficiary' : (userRole == 'nominee' ? 'Nominee' : 'Coordinator');
      await SosService.cancelRequest(
        _activeCase.id,
        reason: finalReason,
        cancelledBy: roleTitle,
      );
      if (mounted) {
        setState(() { _activeCase = _activeCase.copyWith(status: 'cancelled'); _liveLatestStatus = 'cancelled'; });
        AppPopup.showSuccess(
          context,
          title: 'Request Cancelled',
          message: 'Request cancelled successfully. You can raise a new request whenever needed.',
        );
        await _fetchLatestStatus();
      }
    }
  }

  Future<void> _showDropOutDialog(BuildContext context) async {
    final reasonCtrl = TextEditingController(text: 'Beneficiary requested cancellation / dropped out.');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.person_off_rounded, color: AppColors.red, size: 22),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Beneficiary Drop Out',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.navy),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to cancel Case ${widget.sosCase.displayCaseNumber} as "Beneficiary Dropped Out"?',
              style: const TextStyle(fontSize: 13.5, color: AppColors.textDark, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              autocorrect: false,
              enableSuggestions: false,
              spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
              decoration: const InputDecoration(
                labelText: 'Reason / Details for Drop Out *',
                hintText: 'e.g. Patient arranged own transport, felt better, etc.',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Active', style: TextStyle(color: AppColors.textGrey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Confirm Drop Out & Cancel', style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await SosService.cancelCaseAsDropOut(widget.sosCase.id, reason: reasonCtrl.text.trim());
      if (mounted) {
        setState(() { _activeCase = _activeCase.copyWith(status: 'cancelled'); _liveLatestStatus = 'cancelled'; });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Case ${widget.sosCase.displayCaseNumber} cancelled (Beneficiary Dropped Out)'),
            backgroundColor: AppColors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
        await _fetchLatestStatus();
      }
    }
  }

  Future<void> _showCompletionDialog(BuildContext context) async {
    await showServiceCompletionDialog(context, widget.sosCase, onCompleted: () async {
      if (mounted) {
        setState(() { _activeCase = _activeCase.copyWith(status: 'resolved'); _liveLatestStatus = 'resolved'; });
        await _fetchLatestStatus();
      }
    });
  }

  void _showUpdateSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _UpdateSheet(
        caseId: widget.sosCase.id,
        currentStatus: _activeCase.currentStatus,
        onDone: (newStatus) {
          setState(() { _activeCase = _activeCase.copyWith(status: newStatus); _liveLatestStatus = newStatus; });
        },
      ),
    );
  }
}

Future<void> showServiceCompletionDialog(BuildContext context, SosCase sosCase, {VoidCallback? onCompleted}) async {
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
            'Mark Case ${sosCase.displayCaseNumber} as Completed / Closed?',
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
            maxLines: 2,
            autocorrect: false,
            enableSuggestions: false,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            decoration: InputDecoration(
              hintText: 'Enter completion details, remarks, or resolution notes...',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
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
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Yes, Complete Request', style: TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () => Navigator.pop(dlgCtx, true),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    try {
      await SosService.addUpdate(
        sosCase.id,
        'resolved',
        note: noteCtrl.text.trim().isEmpty ? 'Service marked completed' : noteCtrl.text.trim(),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Completion could not be saved. Please try again.'),
        ));
      }
      return;
    }
    if (context.mounted) {
      onCompleted?.call();
      AppPopup.showSuccess(
          context,
          title: 'Service Completed',
          message: 'Service request marked as completed successfully!',
        );
    }
  }
}

class _UpdateSheet extends StatefulWidget {
  final String caseId;
  final String currentStatus;
  final ValueChanged<String>? onDone;
  const _UpdateSheet(
      {required this.caseId, required this.currentStatus, this.onDone});
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  late String _status = widget.currentStatus;
  final _note = TextEditingController();
  bool _busy = false;

  static const operationalStageOrder = [
    'reached_hospital',
    'received_by_volunteer',
    'under_treatment',
    'resolved',
  ];

  static const operationalOptions = {
    'reached_hospital': 'Reached Hospital',
    'received_by_volunteer': 'Field Exec Received Patient',
    'under_treatment': 'Under Treatment / In Consultation',
    'resolved': 'Service Completed',
  };

  @override
  Widget build(BuildContext context) {
    final normCurrent = _CaseDetailScreenState.normalizeStage(widget.currentStatus);
    final currentIdx = operationalStageOrder.indexOf(normCurrent);

    final filteredOptions = Map<String, String>.fromEntries(
      operationalOptions.entries.where((e) {
        final idx = operationalStageOrder.indexOf(e.key);
        if (currentIdx != -1) {
          return idx >= currentIdx;
        }
        return true;
      }),
    );

    // Default to the next milestone if available, or first available
    String defaultVal = filteredOptions.keys.first;
    if (currentIdx != -1 && currentIdx + 1 < operationalStageOrder.length) {
      final nextStage = operationalStageOrder[currentIdx + 1];
      if (filteredOptions.containsKey(nextStage)) {
        defaultVal = nextStage;
      }
    }

    final selectedValue = filteredOptions.containsKey(_status) ? _status : defaultVal;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Update Case Status',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy)),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: selectedValue,
            items: filteredOptions.entries
                .map((e) =>
                    DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _status = v);
            },
            decoration: const InputDecoration(labelText: 'Status Stage'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            autocorrect: false,
            enableSuggestions: false,
            spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
            decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Reached OPD block, waiting for token'),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final chosenStatus = filteredOptions.containsKey(_status) ? _status : defaultVal;
                      final noteText = _note.text.trim();
                      if (chosenStatus == normCurrent && noteText.isEmpty) {
                        Navigator.pop(context);
                        return;
                      }
                      setState(() => _busy = true);
                      try {
                        await SosService.addUpdate(
                          widget.caseId,
                          chosenStatus,
                          note: noteText.isEmpty
                              ? operationalOptions[chosenStatus]
                              : noteText,
                        );
                        if (!mounted) return;
                        widget.onDone?.call(chosenStatus);
                        Navigator.pop(context);
                      } catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('Status could not be saved. Please try again.'),
                          ));
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: _busy
                  ? const AppProgressIndicator()
                  : const Text('Save & Notify'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BeneficiaryRatingCard extends StatefulWidget {
  final SosCase sosCase;
  final bool isBeneficiary;
  final bool highlightFeedback;
  final VoidCallback? onFeedbackSubmitted;
  const _BeneficiaryRatingCard({
    super.key,
    required this.sosCase,
    this.isBeneficiary = true,
    this.highlightFeedback = false,
    this.onFeedbackSubmitted,
  });

  @override
  State<_BeneficiaryRatingCard> createState() => _BeneficiaryRatingCardState();
}

class _BeneficiaryRatingCardState extends State<_BeneficiaryRatingCard> {
  double _selectedRating = 5;
  final _commentCtrl = TextEditingController();
  final Set<String> _selectedTags = {};
  bool _submitted = false;
  bool _initialLoading = true;
  bool _submitting = false;

  static const _quickTags = [
    '⚡ Quick Response',
    '🤝 Helpful Executive',
    '🏥 Smooth Care',
    '🩺 Doctor Advice',
    '💖 Caring Team',
  ];

  static final Map<int, String> _ratingLabels = {
    5: '⭐⭐⭐⭐⭐ Outstanding Service & Care',
    4: '⭐⭐⭐⭐ Very Good Experience',
    3: '⭐⭐⭐ Good / Satisfactory',
    2: '⭐⭐ Needs Improvement',
    1: '⭐ Unsatisfactory',
  };

  @override
  void initState() {
    super.initState();
    _checkExisting();
  }

  Future<void> _checkExisting() async {
    final existing = await DataService.getCaseRating(widget.sosCase.id);
    if (existing != null && mounted) {
      setState(() {
        _selectedRating = double.tryParse(existing['rating']?.toString() ?? '5.0') ?? 5.0;
        _commentCtrl.text = existing['feedback'] ?? '';
        _submitted = true;
        _initialLoading = false;
      });
      widget.onFeedbackSubmitted?.call();
    } else if (mounted) {
      setState(() => _initialLoading = false);
    }
  }

  Future<void> _submitRating() async {
    if (_submitting) return;
    setState(() => _submitting = true);

    final tagsText = _selectedTags.isNotEmpty ? '[${_selectedTags.join(', ')}]' : '';
    final fullFeedback = [tagsText, _commentCtrl.text.trim()].where((s) => s.isNotEmpty).join(' - ');

    try {
      await DataService.saveCaseRating(
        caseId: widget.sosCase.id,
        volunteerId: widget.sosCase.assignedVolunteerId ?? '',
        rating: _selectedRating,
        feedback: fullFeedback,
        beneficiaryName: widget.sosCase.patientName,
        hospitalName: widget.sosCase.hospitalName,
      );

      if (mounted) {
        setState(() {
          _submitted = true;
          _submitting = false;
        });
        widget.onFeedbackSubmitted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎉 Thank you! Your rating & feedback have been recorded.'),
            backgroundColor: AppColors.green,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save feedback: $e'),
            backgroundColor: AppColors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_initialLoading) return const SizedBox.shrink();
    if (!widget.isBeneficiary && !_submitted) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: widget.highlightFeedback || !_submitted ? AppColors.gold : AppColors.green.withOpacity(0.5),
          width: widget.highlightFeedback ? 2.0 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (widget.highlightFeedback ? AppColors.gold : const Color(0xFF000000)).withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: _submitted ? const Color(0xFFDCFCE7) : const Color(0xFFFEF08A),
                child: Icon(
                  _submitted ? Icons.check_circle_rounded : Icons.star_rounded,
                  color: _submitted ? AppColors.green : const Color(0xFFCA8A04),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      !widget.isBeneficiary
                          ? 'Beneficiary Service Rating: ⭐ ${_selectedRating.toStringAsFixed(1)} / 5.0'
                          : (_submitted ? 'Service Rating Submitted ✓' : 'Rate Your Care Experience ⭐'),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.navy),
                    ),
                    Text(
                      _ratingLabels[_selectedRating.toInt()] ?? 'Rating: ${_selectedRating.toStringAsFixed(1)} Stars',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF854D0E)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_submitted) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Row(
                        children: List.generate(5, (i) {
                          return Icon(
                            (i + 1) <= _selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                            color: AppColors.gold,
                            size: 20,
                          );
                        }),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_selectedRating.toStringAsFixed(1)} / 5.0',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.navy),
                      ),
                    ],
                  ),
                  if (_commentCtrl.text.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '"${_commentCtrl.text}"',
                      style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF166534)),
                    ),
                  ],
                  const SizedBox(height: 4),
                  const Text(
                    'Thank you for helping us recognize our care team!',
                    style: TextStyle(fontSize: 11, color: AppColors.textGrey),
                  ),
                ],
              ),
            ),
          ] else ...[
            const Text(
              'How satisfied were you with the emergency response, field executive, and hospital coordination?',
              style: TextStyle(fontSize: 12, color: AppColors.textGrey, height: 1.4),
            ),
            const SizedBox(height: 12),
            // Star Row
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (i) {
                final starVal = (i + 1).toDouble();
                return IconButton(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  constraints: const BoxConstraints(),
                  onPressed: () => setState(() => _selectedRating = starVal),
                  icon: Icon(
                    starVal <= _selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: const Color(0xFFEAB308),
                    size: 36,
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            // Quick Tags with fixed size (showCheckmark: false prevents line wrapping jumps)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickTags.map((tag) {
                final isSelected = _selectedTags.contains(tag);
                return FilterChip(
                  showCheckmark: false,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  label: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? Colors.white : AppColors.navy,
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: AppColors.navy,
                  backgroundColor: const Color(0xFFF1F5F9),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: isSelected ? AppColors.navy : const Color(0xFFCBD5E1),
                      width: 1.0,
                    ),
                  ),
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedTags.add(tag);
                      } else {
                        _selectedTags.remove(tag);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentCtrl,
              maxLines: 2,
              autocorrect: false,
              enableSuggestions: false,
              spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
              scrollPadding: const EdgeInsets.only(bottom: 140),
              decoration: const InputDecoration(
                hintText: 'Add comments, compliments, or suggestions (optional)...',
                contentPadding: EdgeInsets.all(12),
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _submitting ? null : _submitRating,
                child: _submitting
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: AppProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Submitting Feedback...',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ],
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.send_rounded, size: 16, color: Colors.white),
                          SizedBox(width: 8),
                          Text(
                            'Submit Rating & Feedback',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
                onPressed: () {
                  final caseNum = widget.sosCase.displayCaseNumber;
                  final uri = Uri.parse('mailto:admin@abhayam.in?subject=Feedback%20for%20Care%20Request%20$caseNum');
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.mail_outline_rounded, size: 14, color: AppColors.textGrey),
                label: const Text(
                  'Or email feedback directly to admin@abhayam.in',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textGrey, decoration: TextDecoration.underline),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
