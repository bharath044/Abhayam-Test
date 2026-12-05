import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'image_picker_helper.dart';
import 'theme.dart';
import 'models.dart';
import 'services.dart';
import 'app_popup.dart';
export 'app_popup.dart';
import '../screens/case_detail_screen.dart';
import '../main.dart';

/// ── Splash footer: sweeping navy band with red + gold rim (matches design) ──
/// The curve rises from lower-left up toward the right, with a thick red band
/// and a thin gold line along the top edge, navy filling below.
class SplashCurve extends StatelessWidget {
  final double height;
  final Widget child;
  const SplashCurve({super.key, this.height = 300, required this.child});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(children: [
        // Red wave rim (highest layer)
        ClipPath(
          clipper: const _SplashWaveClipper(topOffset: 0),
          child: Container(
            height: height,
            width: double.infinity,
            color: AppColors.red,
          ),
        ),
        // Gold wave rim (middle layer, offset 6px down)
        ClipPath(
          clipper: const _SplashWaveClipper(topOffset: 6),
          child: Container(
            height: height,
            width: double.infinity,
            color: AppColors.gold,
          ),
        ),
        // Navy main body (front layer, offset 12px down)
        ClipPath(
          clipper: const _SplashWaveClipper(topOffset: 12),
          child: Container(
            height: height,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.navy, AppColors.navyDark],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: child,
          ),
        ),
      ]),
    );
  }
}

class _SplashWaveClipper extends CustomClipper<Path> {
  final double topOffset;
  const _SplashWaveClipper({this.topOffset = 0});

  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height, o = topOffset;
    final path = Path();
    path.moveTo(0, h * 0.14 + o);
    path.cubicTo(
      w * 0.35, h * 0.28 + o,
      w * 0.68, h * 0.20 + o,
      w, h * 0.25 + o,
    );
    path.lineTo(w, h);
    path.lineTo(0, h);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _SplashWaveClipper oldDelegate) =>
      oldDelegate.topOffset != topOffset;
}


/// ── Login/Register top: solid navy with a white dome arching up into it ──
class TopArch extends StatelessWidget {
  final double height;
  const TopArch({super.key, this.height = 150});
  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: _TopArchClipper(),
        child: Container(
          height: height,
          width: double.infinity,
          color: AppColors.navy,
        ),
      );
}

class _TopArchClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width, h = size.height;
    const arch = 30.0; // how far the white dome bulges up
    return Path()
      ..lineTo(0, h)
      ..quadraticBezierTo(w / 2, h - 2 * arch, w, h)
      ..lineTo(w, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

/// ── Page indicator dots (splash) ──
class PageDots extends StatelessWidget {
  final int count, active;
  const PageDots({super.key, this.count = 3, this.active = 1});
  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (int i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == active ? 9 : 8,
              height: i == active ? 9 : 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == active
                    ? AppColors.red
                    : const Color(0xFF5C6F9C),
              ),
            ),
        ],
      );
}

/// ── Trust logo block ──
class BrandLogo extends StatelessWidget {
  final double size;
  const BrandLogo({super.key, this.size = 160});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/logo.png',
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => Icon(Icons.shield, color: AppColors.navy, size: size * 0.6),
      );
}

/// ── Love · Support · Service row ──
class LoveSupportService extends StatelessWidget {
  const LoveSupportService({super.key});
  @override
  Widget build(BuildContext context) {
    TextStyle s = const TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: AppColors.textDark,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.favorite, color: AppColors.red, size: 15),
        const SizedBox(width: 4),
        Text('Love', style: s),
        const SizedBox(width: 14),
        const Icon(Icons.handshake, color: AppColors.red, size: 15),
        const SizedBox(width: 4),
        Text('Support', style: s),
        const SizedBox(width: 14),
        const Icon(Icons.volunteer_activism, color: AppColors.red, size: 15),
        const SizedBox(width: 4),
        Text('Service', style: s),
      ],
    );
  }
}

/// ── Rounded navy header card (top of every role dashboard, matches deck) ──
class NavyHeader extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const NavyHeader(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.fromLTRB(18, 16, 18, 18)});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              colors: [AppColors.navy, AppColors.navyDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: child,
      );
}

/// ── Dark stat pill (e.g. "3 Active SOS") shown in a row inside the header ──
class StatPill extends StatelessWidget {
  final String value, label;
  final Color valueColor;
  final VoidCallback? onTap;
  const StatPill(
      {super.key,
      required this.value,
      required this.label,
      this.valueColor = Colors.white,
      this.onTap});
  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Text(value,
                  style: TextStyle(
                      color: valueColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(color: Colors.white70, fontSize: 10.5)),
            ]),
          ),
        ),
      );
}

/// ── 2×2 quick-action grid tile (icon avatar + title + subtitle) ──
class GridActionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, subtitle;
  final VoidCallback onTap;
  const GridActionCard(
      {super.key,
      required this.icon,
      required this.color,
      required this.title,
      required this.subtitle,
      required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: InfoCard(
        padding: const EdgeInsets.all(12),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 10),
              Text(title,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textGrey, height: 1.2),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ]),
      ),
    );
  }
}

/// ── Coloured avatar with initials or uploaded profile photo ──
class InitialsAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final Color bg, fg;
  final double radius;
  const InitialsAvatar(
      {super.key,
      required this.name,
      this.photoUrl,
      this.bg = const Color(0xFFE8EAF6),
      this.fg = AppColors.navy,
      this.radius = 22});

  String get _initials {
    final cleanName = name.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim();
    final parts = cleanName.split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.length == 1
        ? parts.first.substring(0, 1).toUpperCase()
        : (parts.first[0] + parts.last[0]).toUpperCase();
  }

  Uint8List? _decodeBase64(String str) {
    try {
      String clean = str.trim();
      if (clean.startsWith('data:')) {
        final commaIdx = clean.indexOf(',');
        if (commaIdx != -1) {
          clean = clean.substring(commaIdx + 1);
        }
      }
      clean = clean.replaceAll('\\', '').replaceAll(RegExp(r'\s+'), '');
      if (clean.length % 4 != 0) {
        clean = clean.padRight(clean.length + (4 - clean.length % 4), '=');
      }
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  Widget _buildFallback() {
    return Center(
      child: Text(
        _initials,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: radius * .75,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    if (url != null && url.isNotEmpty && url != 'null' && !url.startsWith('https://images.unsplash')) {
      if (url.startsWith('data:') || (!url.startsWith('http://') && !url.startsWith('https://') && url.length > 50)) {
        final bytes = _decodeBase64(url);
        if (bytes != null && bytes.isNotEmpty) {
          return Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bg,
            ),
            child: ClipOval(
              child: Image.memory(
                bytes,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallback(),
              ),
            ),
          );
        }
      } else if (url.startsWith('http://') || url.startsWith('https://')) {
        return Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bg,
          ),
          child: ClipOval(
            child: Image.network(
              url,
              width: radius * 2,
              height: radius * 2,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) {
                if (url.contains('app.abhayam.in/uploads/')) {
                  final fallbackUrl = url.replaceFirst('app.abhayam.in/uploads/', 'abhayam.in/uploads/');
                  return Image.network(
                    fallbackUrl,
                    width: radius * 2,
                    height: radius * 2,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _buildFallback(),
                  );
                }
                return _buildFallback();
              },
            ),
          ),
        );
      }
    }

    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
      ),
      child: _buildFallback(),
    );
  }
}

/// ── Small coloured tag/badge ("New", "Paid ✓", "In Progress") ──
class TagBadge extends StatelessWidget {
  final String text;
  final Color color;
  const TagBadge(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
      );
}

/// ── Section header text ──
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Text(text,
            style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark)),
      );
}

/// ── Section card ──
class InfoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const InfoCard(
      {super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 5)),
          ],
        ),
        child: child,
      );
}

/// ── Big pulsing SOS button ──
class SosButton extends StatefulWidget {
  final VoidCallback onPressed;
  const SosButton({super.key, required this.onPressed});
  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 2))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return GestureDetector(
          onTap: widget.onPressed,
          child: Stack(alignment: Alignment.center, children: [
            for (final d in [0.0, .5])
              Container(
                width: 200 + 70 * ((t + d) % 1),
                height: 200 + 70 * ((t + d) % 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.red
                      .withValues(alpha: .25 * (1 - ((t + d) % 1))),
                ),
              ),
            Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                    colors: [AppColors.red, AppColors.redDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.red.withValues(alpha: .5),
                      blurRadius: 30,
                      offset: const Offset(0, 10)),
                ],
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.emergency, color: Colors.white, size: 64),
                  SizedBox(height: 4),
                  Text('EMERGENCY',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5)),
                ],
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// ── Case status vertical timeline ──
class StatusTimeline extends StatelessWidget {
  final List<CaseUpdate> updates;
  final String? serviceType;
  const StatusTimeline({super.key, required this.updates, this.serviceType});

  @override
  Widget build(BuildContext context) {
    if (updates.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Text('No updates yet.'),
      );
    }
    final bool isOther = serviceType != null &&
        (serviceType!.toLowerCase().contains('other') || serviceType! == 'Others');
    final bool isTele = serviceType != null &&
        (serviceType!.toLowerCase().contains('tele') || serviceType! == 'Tele Consultation');
    final bool isOtherOrTele = isOther || isTele;

    final cleanUpdates = <CaseUpdate>[];
    for (final u in updates) {
      final curNote = (u.note ?? '').split('⟦BEN|').first.trim();

      // Filter out Field Executive assignment steps completely for Others and Tele Consultation
      if (isOtherOrTele) {
        if (u.status == 'volunteer_assigned' ||
            curNote.contains('Assigned to ') ||
            curNote.contains('Assigned by') ||
            curNote.contains('Field Executive')) {
          continue;
        }
      }

      if (cleanUpdates.isEmpty) {
        cleanUpdates.add(u);
      } else {
        final last = cleanUpdates.last;
        final lastNote = (last.note ?? '').split('⟦BEN|').first.trim();

        if (last.status == u.status) {
          // Only de-duplicate if exact duplicate network echo (same note and created within 3 seconds)
          if (lastNote == curNote && u.createdAt.difference(last.createdAt).inSeconds.abs() < 3) {
            continue;
          }
          // Both entries must be preserved as distinct timeline entries so multiple remarks are never lost!
          cleanUpdates.add(u);
          continue;
        }
        cleanUpdates.add(u);
      }
    }
    return Column(
      children: [
        for (int i = 0; i < cleanUpdates.length; i++)
          _tile(context, cleanUpdates[i], i == cleanUpdates.length - 1),
      ],
    );
  }

  Widget _tile(BuildContext context, CaseUpdate u, bool last) {
    final bool isOther = serviceType != null &&
        (serviceType!.toLowerCase().contains('other') || serviceType! == 'Others');
    final bool isTele = serviceType != null &&
        (serviceType!.toLowerCase().contains('tele') || serviceType! == 'Tele Consultation');
    final bool isOtherOrTele = isOther || isTele;

    var label = caseStatusLabels[u.status] ?? u.status;
    final time = DateFormat('dd MMM yyyy · hh:mm a').format(u.createdAt);
    final rawNote = (u.status == 'volunteer_assigned' &&
            (u.note == null ||
                u.note!.isEmpty ||
                u.note == 'Assigned by secretary' ||
                u.note == 'Assigned by Coordinator' ||
                u.note!.startsWith('Request Details Updated')))
        ? (isOther ? 'Care Support Allocated' : 'Assigned to Field Executive')
        : u.note;
    // strip the hidden ⟦BEN|name|phone⟧ tag from any displayed note
    var noteText = rawNote?.split('⟦BEN|').first.trim();

    if (isOtherOrTele && noteText != null && noteText.isNotEmpty) {
      // Remove any hospital reference for Others / Tele Consultation
      noteText = noteText.replaceAll(RegExp(r'\s*(?:·\s*)?Hospital\s*:\s*[^·\n|]+', caseSensitive: false), '').trim();
      if (isOther && noteText.contains('Assigned to')) {
        noteText = 'Care assistance request allocated';
      }
    }

    final isReopened = u.status == 'reopened' ||
        (noteText != null &&
            (noteText.toLowerCase().contains('request reopened') ||
             noteText.toLowerCase().contains('reopened by')));
    final isTransfer = noteText != null &&
        (noteText.contains('transferred') ||
            noteText.contains('cancelled due to hospital change') ||
            noteText.contains('Reassigned'));
    final isHospitalEdit = u.status != 'volunteer_assigned' &&
        noteText != null &&
        (noteText.contains('Request Details Updated') || noteText.contains('Hospital changed'));

    if (isReopened) {
      label = 'Request Reopened';
    } else if (isTransfer) {
      label = isOther ? 'Care Support Reassigned' : 'Field Executive Reassigned';
    } else if (u.status == 'volunteer_assigned') {
      label = isOther ? 'Care Support Assigned' : 'Field Executive Assigned';
    } else if (isHospitalEdit) {
      label = isOther ? 'Service Request Updated' : 'Hospital & Request Updated';
    }

    final isDischargedOrClosed = ['discharged', 'closed', 'resolved', 'cancelled'].contains(u.status);
    final isTransferOrEdit = isTransfer || isHospitalEdit;
    final bulletColor = isReopened
        ? const Color(0xFF2563EB)
        : (isDischargedOrClosed
            ? AppColors.green
            : (isTransferOrEdit
                ? const Color(0xFFF59E0B)
                : (last ? AppColors.red : AppColors.green)));
    final labelColor = isReopened
        ? const Color(0xFF1D4ED8)
        : (isDischargedOrClosed
            ? AppColors.green
            : (isTransferOrEdit
                ? const Color(0xFFD97706)
                : (last ? AppColors.red : AppColors.textDark)));
    final isCustomNote = noteText != null && noteText.isNotEmpty && !noteText.startsWith('Status updated to');

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bulletColor,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 3)],
            ),
          ),
          if (!last)
            Expanded(child: Container(width: 2.0, color: AppColors.border)),
        ]),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: labelColor)),
              if (isCustomNote) ...[
                const SizedBox(height: 5),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: isReopened
                        ? const Color(0xFFEFF6FF)
                        : (isTransferOrEdit ? const Color(0xFFFFFBEB) : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isReopened
                          ? const Color(0xFFBFDBFE)
                          : (isTransferOrEdit ? const Color(0xFFFDE68A) : const Color(0xFFCBD5E1)),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isReopened
                            ? Icons.replay_rounded
                            : (isTransfer
                                ? Icons.swap_horiz_rounded
                                : (isHospitalEdit ? Icons.edit_note_rounded : Icons.mode_comment_outlined)),
                        size: 15,
                        color: isReopened
                            ? const Color(0xFF2563EB)
                            : (isTransferOrEdit ? const Color(0xFFD97706) : AppColors.navy),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          noteText,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isReopened
                                ? const Color(0xFF1E40AF)
                                : (isTransferOrEdit ? const Color(0xFF92400E) : AppColors.textDark),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
              ],
              const SizedBox(height: 1),
              Text(time,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textGrey)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// ── Status chip ──
class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip({super.key, required this.status});
  @override
  Widget build(BuildContext context) {
    final s = status.toLowerCase().trim();
    final Color color;
    if (['cancelled', 'dropped'].contains(s)) {
      color = const Color(0xFFDC2626);
    } else if (s == 'triggered') {
      color = AppColors.red;
    } else if (['closed', 'discharged', 'resolved', 'completed'].contains(s)) {
      color = AppColors.green;
    } else {
      color = AppColors.gold;
    }

    final String en;
    switch (status.toLowerCase().trim()) {
      case 'volunteer_assigned':
      case 'assigned':
        en = 'Assigned';
        break;
      case 'ambulance_dispatched':
        en = 'Accepted';
        break;
      case 'reached_hospital':
        en = 'At Hospital';
        break;
      case 'received_by_volunteer':
        en = 'Received';
        break;
      case 'under_treatment':
      case 'in_progress':
      case 'ongoing':
        en = 'In Progress';
        break;
      case 'discharged':
        en = 'Discharged';
        break;
      case 'closed':
        en = 'Closed';
        break;
      case 'resolved':
      case 'completed':
        en = 'Completed';
        break;
      case 'cancelled':
      case 'dropped':
        en = 'Cancelled';
        break;
      case 'scheduled':
        en = 'Scheduled';
        break;
      case 'triggered':
        en = 'Pending';
        break;
      case 'secretary_notified':
        en = 'Notified';
        break;
      default:
        en = (caseStatusLabels[status] ?? status).split('·').first.trim();
    }

    return Container(
      constraints: const BoxConstraints(maxWidth: 110),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .4)),
      ),
      child: Text(
        en,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

/// ── Service Type Badge (Emergency, OP Service, IP Service, Tele Consultation, Others) ──
class ServiceTypeBadge extends StatelessWidget {
  final String serviceType;
  final bool isCompact;
  const ServiceTypeBadge({super.key, required this.serviceType, this.isCompact = false});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    IconData icon;
    String label = serviceType;

    final norm = serviceType.toLowerCase().trim();
    if (norm.contains('op') || norm.contains('outpatient')) {
      bg = const Color(0xFFE0F2FE); // light sky blue
      fg = const Color(0xFF0284C7); // deep sky blue
      icon = Icons.local_hospital_outlined;
      label = 'OP Service';
    } else if (norm.contains('ip') || norm.contains('inpatient') || norm.contains('admission')) {
      bg = const Color(0xFFF3E8FF); // light purple
      fg = const Color(0xFF7E22CE); // deep purple
      icon = Icons.hotel_rounded;
      label = 'IP Service';
    } else if (norm.contains('tele') || norm.contains('consultation') || norm.contains('doctor')) {
      bg = const Color(0xFFFEF3C7); // light amber
      fg = const Color(0xFFD97706); // deep amber
      icon = Icons.video_call_rounded;
      label = 'Tele Consultation';
    } else if (norm.contains('other') || norm.contains('custom')) {
      bg = const Color(0xFFF1F5F9); // slate
      fg = const Color(0xFF475569); // dark slate
      icon = Icons.handshake_outlined;
      label = 'Others';
    } else {
      bg = const Color(0xFFFEE2E2); // light red
      fg = const Color(0xFFDC2626); // deep red
      icon = Icons.emergency_rounded;
      label = 'Emergency';
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 8, vertical: isCompact ? 2 : 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.3), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: isCompact ? 11 : 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: isCompact ? 10 : 11,
              fontWeight: FontWeight.w700,
              color: fg,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// ── HD Vector Elder Care Icon: glowing red emblem with white caring hands vector ──
class ElderCareIcon extends StatelessWidget {
  const ElderCareIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.red,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          )
        ],
      ),
      child: const Center(
        child: Icon(
          Icons.volunteer_activism,
          color: Colors.white,
          size: 30,
        ),
      ),
    );
  }
}

/// ── Profile Image Picker Widget for form screens ──
class ProfileImagePicker extends StatefulWidget {
  final String? initialUrl;
  final ValueChanged<String> onImageSelected;
  final String role; // 'beneficiary', 'volunteer', 'field_executive', 'secretary', 'nominee'

  const ProfileImagePicker({
    super.key,
    this.initialUrl,
    required this.onImageSelected,
    this.role = 'beneficiary',
  });

  @override
  State<ProfileImagePicker> createState() => _ProfileImagePickerState();
}

class _ProfileImagePickerState extends State<ProfileImagePicker> {
  String? _selectedUrl;

  @override
  void initState() {
    super.initState();
    _selectedUrl = widget.initialUrl;
  }

  @override
  void didUpdateWidget(ProfileImagePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialUrl != oldWidget.initialUrl) {
      setState(() => _selectedUrl = widget.initialUrl);
    }
  }

  void _pickImageWeb({required bool liveCamera}) {
    pickImagePlatform(
      liveCamera: liveCamera,
      onSelected: (result) {
        if (mounted) {
          setState(() => _selectedUrl = result);
          widget.onImageSelected(result);
        }
      },
    );
  }

  void _removePhoto() {
    if (mounted) {
      setState(() => _selectedUrl = null);
      widget.onImageSelected('');
    }
  }

  void _showImageOptions() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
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
                    'Profile Photo Options 📷',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.navy),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.camera_alt_rounded, size: 20),
                      label: const Text('Live Camera', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _pickImageWeb(liveCamera: true);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.gold,
                        foregroundColor: AppColors.navy,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.photo_library_rounded, size: 20),
                      label: const Text('Gallery / WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _pickImageWeb(liveCamera: false);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Take a photo directly or choose from Gallery / WhatsApp Images',
                  style: TextStyle(fontSize: 11, color: AppColors.textGrey, fontWeight: FontWeight.w500),
                ),
              ),
              if (_selectedUrl != null && _selectedUrl!.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.red,
                      side: const BorderSide(color: AppColors.red),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Remove Photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _removePhoto();
                    },
                  ),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.softBlue.withOpacity(0.3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.softBlue),
      ),
      child: Column(
        children: [
          Center(
            child: InkWell(
              onTap: _showImageOptions,
              borderRadius: BorderRadius.circular(40),
              child: Stack(
                children: [
                  InitialsAvatar(
                    name: 'User',
                    photoUrl: _selectedUrl,
                    radius: 36,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: const BoxDecoration(
                        color: AppColors.navy,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.camera_alt, color: Colors.white, size: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          InkWell(
            onTap: _showImageOptions,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _selectedUrl != null ? Icons.check_circle : Icons.upload_file,
                  size: 15,
                  color: _selectedUrl != null ? AppColors.green : AppColors.navy,
                ),
                const SizedBox(width: 4),
                Text(
                  _selectedUrl != null
                      ? 'Profile Photo Attached ✓'
                      : (widget.role == 'beneficiary'
                          ? 'Upload Profile Photo (Optional) 📷'
                          : 'Upload / Select Profile Photo 📷'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _selectedUrl != null ? AppColors.green : AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ── Global In-App Real-time Floating Notification Banner with Audio ──
class GlobalRealtimeAlertOverlay extends StatefulWidget {
  final Widget child;
  const GlobalRealtimeAlertOverlay({super.key, required this.child});

  @override
  State<GlobalRealtimeAlertOverlay> createState() => _GlobalRealtimeAlertOverlayState();
}

class _GlobalRealtimeAlertOverlayState extends State<GlobalRealtimeAlertOverlay>
    with SingleTickerProviderStateMixin {
  StreamSubscription<RealtimeAlertEvent>? _sub;
  RealtimeAlertEvent? _currentAlert;
  late AnimationController _animCtrl;
  late Animation<Offset> _offsetAnim;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 380));
    _offsetAnim =
        Tween<Offset>(begin: const Offset(0, -1.2), end: Offset.zero).animate(
      CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic),
    );

    _sub = SosService.realtimeAlertStream.listen((event) {
      if (mounted) {
        _showAlert(event);
      }
    });
  }

  void _showAlert(RealtimeAlertEvent event) {
    _dismissTimer?.cancel();
    setState(() {
      _currentAlert = event;
    });
    _animCtrl.forward();
    _dismissTimer = Timer(const Duration(seconds: 7), () {
      if (mounted) {
        _animCtrl.reverse().then((_) {
          if (mounted) setState(() => _currentAlert = null);
        });
      }
    });
  }

  void _dismissNow() {
    _dismissTimer?.cancel();
    _animCtrl.reverse().then((_) {
      if (mounted) setState(() => _currentAlert = null);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _dismissTimer?.cancel();
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alert = _currentAlert;
    return Stack(
      children: [
        widget.child,
        if (alert != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: SlideTransition(
                position: _offsetAnim,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Material(
                    elevation: 12,
                    borderRadius: BorderRadius.circular(16),
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: alert.type == 'emergency'
                              ? [
                                  const Color(0xFFDC2626),
                                  const Color(0xFF991B1B)
                                ]
                              : (alert.type == 'new_request'
                                  ? [
                                      const Color(0xFF1E40AF),
                                      const Color(0xFF1E3A8A)
                                    ]
                                  : [
                                      const Color(0xFF16A34A),
                                      const Color(0xFF15803D)
                                    ]),
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.22),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              alert.type == 'emergency'
                                  ? Icons.emergency_rounded
                                  : (alert.type == 'new_request'
                                      ? Icons.notifications_active_rounded
                                      : Icons.check_circle_rounded),
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  alert.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  alert.body,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (alert.sosCase != null) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.navy,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: () {
                                final sc = alert.sosCase!;
                                _dismissNow();
                                rootNavigatorKey.currentState?.push(
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          CaseDetailScreen(sosCase: sc)),
                                );
                              },
                              child: const Text('View',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11.5)),
                            ),
                          ],
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.close,
                                color: Colors.white70, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: _dismissNow,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

