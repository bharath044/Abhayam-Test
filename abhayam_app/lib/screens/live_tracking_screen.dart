import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

/// Live location of a field executive — map pin + last-seen, streamed in
/// realtime. Used by Coordinator, Admin, Nominee, Beneficiary and Field Executive.
/// Always shows the Field Executive name, phone, Call button, and latest status notes.
class LiveTrackingScreen extends StatelessWidget {
  final String volunteerId;
  final String title;
  final String? staffName;
  final String? staffPhone;
  final String? staffPhoto;
  final String? caseNumber;
  final String? beneficiaryName;
  final String? latestStatus;
  final String? latestNote;
  final String? caseId;

  const LiveTrackingScreen({
    super.key,
    required this.volunteerId,
    this.title = 'Field Executive',
    this.staffName,
    this.staffPhone,
    this.staffPhoto,
    this.caseNumber,
    this.beneficiaryName,
    this.latestStatus,
    this.latestNote,
    this.caseId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text(caseNumber != null ? 'Tracking · $caseNumber' : 'Track $title'),
        elevation: 1,
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: LocationService.volunteerLocationStream(volunteerId),
        builder: (context, snap) {
          final row = snap.data;
          final lat = double.tryParse(row?['current_lat']?.toString() ?? '');
          final lng = double.tryParse(row?['current_lng']?.toString() ?? '');
          final updated = row?['location_updated_at'] != null
              ? DateTime.tryParse(row!['location_updated_at'].toString())?.toLocal()
              : null;

          final hasLocation = lat != null && lng != null;
          final mapUrl = hasLocation
              ? 'https://staticmap.openstreetmap.de/staticmap.php?center=$lat,$lng&zoom=15&size=640x360&markers=$lat,$lng,red-pushpin'
              : null;
          final gmaps = hasLocation ? 'https://www.google.com/maps/search/?api=1&query=$lat,$lng' : null;
          final ago = updated == null ? 'unknown' : _ago(DateTime.now().difference(updated));

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1. Field Executive Contact Card (Always visible at top)
              _buildStaffCard(context),
              const SizedBox(height: 14),

              // 2. Case & Status Notes Overview Card
              _buildStatusNoteCard(),
              const SizedBox(height: 14),

              // 3. Map View / Location Section
              if (hasLocation) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(
                      mapUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: AppColors.navy.withValues(alpha: .06),
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.map, size: 48, color: AppColors.navy),
                              SizedBox(height: 8),
                              Text('Map preview unavailable — use Open in Maps'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                InfoCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: Color(0xFFE8F5E9),
                            child: Icon(Icons.my_location, color: AppColors.green),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Live location',
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                Text('Updated $ago',
                                    style: const TextStyle(color: AppColors.textGrey, fontSize: 12.5)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.green.withValues(alpha: .15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text('● LIVE',
                                style: TextStyle(color: AppColors.green, fontSize: 11.5, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text('Lat ${lat.toStringAsFixed(5)},  Lng ${lng.toStringAsFixed(5)}',
                          style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.map_rounded),
                          label: const Text('Open in Google Maps'),
                          onPressed: () => launchUrl(Uri.parse(gmaps!), mode: LaunchMode.externalApplication),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (['resolved', 'completed', 'discharged', 'closed', 'cancelled'].contains((latestStatus ?? '').toLowerCase())) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                    boxShadow: const [
                      BoxShadow(color: Color(0x08000000), blurRadius: 6, offset: Offset(0, 2)),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: Color(0xFFDCFCE7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Service Assistance Concluded',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Color(0xFF15803D)),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'This service request has been completed and closed. Live location broadcasting is concluded.',
                              style: TextStyle(fontSize: 12, color: Color(0xFF166534)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // 4. Case Updates Timeline
              if (caseId != null && caseId!.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildTimelineSection(),
              ],

              const SizedBox(height: 14),
              const Text(
                'Live tracking updates in real-time as the executive assists the beneficiary.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.textGrey),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusNoteCard() {
    final displayStatus = latestStatus != null
        ? (caseStatusLabels[latestStatus] ?? latestStatus!)
        : 'Request Accepted';

    final cleanNote = latestNote?.split('⟦BEN|').first.trim();
    final hasNote = cleanNote != null &&
        cleanNote.isNotEmpty &&
        !cleanNote.startsWith('Status updated to') &&
        !cleanNote.startsWith('Request Details Updated') &&
        !cleanNote.startsWith('Hospital changed');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x08000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Current Status',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textGrey),
              ),
              if (caseNumber != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    caseNumber!,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.navy),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  displayStatus,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.navy),
                ),
              ),
            ],
          ),
          if (beneficiaryName != null && beneficiaryName!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Beneficiary: $beneficiaryName',
              style: const TextStyle(fontSize: 12, color: AppColors.textDark, fontWeight: FontWeight.w500),
            ),
          ],
          if (hasNote) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFCBD5E1), width: 0.8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.mode_comment_outlined, size: 15, color: AppColors.navy),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Field Executive Notes / Remarks:',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textGrey),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          cleanNote,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textDark, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimelineSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x08000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.history_rounded, size: 17, color: AppColors.navy),
              SizedBox(width: 6),
              Text(
                'Case Status & Notes Timeline',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: AppColors.navy),
              ),
            ],
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<CaseUpdate>>(
            stream: SosService.updatesStream(caseId!),
            builder: (context, snap) {
              final upds = snap.data ?? [];
              if (upds.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No status updates recorded yet.', style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
                );
              }
              return StatusTimeline(updates: upds);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(BuildContext context) {
    String effectiveName = (staffName ?? '').trim();
    String effectivePhone = (staffPhone ?? '').trim();
    String? effectivePhoto = staffPhoto;

    if (effectiveName.isNotEmpty && effectiveName != 'Field Executive' && effectivePhone.isNotEmpty) {
      return _renderExecutiveCard(
        name: effectiveName,
        phone: effectivePhone,
        photoUrl: effectivePhoto,
      );
    }

    return FutureBuilder<Profile?>(
      future: AuthService.getProfileById(volunteerId),
      builder: (context, snap) {
        final p = snap.data;
        final name = (p?.fullName != null && p!.fullName.isNotEmpty)
            ? p.fullName
            : (effectiveName.isNotEmpty ? effectiveName : 'Field Executive');
        final phone = (p?.phone != null && p!.phone!.isNotEmpty)
            ? p.phone!
            : effectivePhone;
        final photo = p?.photoUrl ?? effectivePhoto;
        final role = p?.role == 'volunteer' ? 'Volunteer' : 'Field Executive';

        return _renderExecutiveCard(
          name: name,
          phone: phone,
          photoUrl: photo,
          role: role,
        );
      },
    );
  }

  Widget _renderExecutiveCard({
    required String name,
    required String phone,
    String? photoUrl,
    String role = 'Field Executive',
  }) {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');

    return Container(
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
            name: name,
            photoUrl: photoUrl,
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
                  '${role.toUpperCase()} • ASSIGNED & ON DUTY',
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
                  name,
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
                        cleanPhone.isNotEmpty ? cleanPhone : 'Contact Staff',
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
          if (cleanPhone.isNotEmpty) ...[
            const SizedBox(width: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 1,
              ),
              icon: const Icon(Icons.phone, size: 14),
              label: const Text('Call', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              onPressed: () => launchUrl(Uri.parse('tel:$cleanPhone')),
            ),
          ],
        ],
      ),
    );
  }

  String _ago(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds}s ago';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    return '${d.inHours} hr ago';
  }
}
