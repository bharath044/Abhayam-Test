import 'package:flutter/material.dart';

class PendingOtherServicesBanner extends StatelessWidget {
  final int count;
  final VoidCallback onOpen;

  const PendingOtherServicesBanner({
    super.key,
    required this.count,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF0FDFA),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF0D9488), width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 600;
              final details = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$count Other Service Request${count == 1 ? '' : 's'} Pending Action',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Elder assistance / hospital commute / medicine delivery waiting for assignment or completion.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF134E4A),
                      height: 1.3,
                    ),
                  ),
                ],
              );
              final action = TextButton.icon(
                onPressed: onOpen,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF0F766E),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: const Text('Open Hub'),
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.medical_services_rounded,
                    color: Color(0xFF0D9488),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        details,
                        if (compact) ...[const SizedBox(height: 4), action],
                      ],
                    ),
                  ),
                  if (!compact) ...[const SizedBox(width: 12), action],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
